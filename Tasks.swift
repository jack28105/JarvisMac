import SwiftUI
import AVFoundation

enum Action {
    case launch(URL), click(String), type(String), scroll(Int32), key(String)
    case folder(URL), search(String), note(String), inspect(String)
    var label:String {
        switch self {
        case .launch(let url): return "启动 " + (aliases.first{$0.value == url.deletingPathExtension().lastPathComponent}?.key ?? url.deletingPathExtension().lastPathComponent)
        case .click(let text): return "查找并点击「\(text)」"
        case .type(let text): return "输入「\(text)」"
        case .scroll(let lines): return lines > 0 ? "向上滚动" : "向下滚动"
        case .key(let name): return name
        case .folder(let url): return "打开文件夹 " + url.lastPathComponent
        case .search(let text): return "在浏览器用必应搜索「\(text)」"
        case .note(let text): return "在桌面新建文本文件，内容为「\(text)」"
        case .inspect(let q): return "读取主屏幕 · " + q
        }
    }
}
let shortcuts:[String:CGKeyCode]=["新建文档":45,"新建标签页":17,"全选":0,"复制":8,"粘贴":9,"查找":3,"撤销":6,"放大":24,"缩小":27]
let ends=CharacterSet(charactersIn:"，,。！!；; ").union(.whitespacesAndNewlines)
func parts(_ text:String) -> [String] {
    var s=text.trimmingCharacters(in:ends)
    for prefix in ["贾维斯","请","帮我","先"] where s.hasPrefix(prefix) {
        s=String(s.dropFirst(prefix.count)).trimmingCharacters(in:ends)
    }
    for join in ["，然后","然后","接着","，再","并且","随后","；",";","\n"] {
        s=s.replacingOccurrences(of:join,with:"\n")
    }
    return s.components(separatedBy:"\n").map{$0.trimmingCharacters(in:ends)}.filter{!$0.isEmpty}
}
func direct(_ s:String) throws -> [Action]? {
    if ["往下滚","向下滚动","下滑","向下翻页","下一页"].contains(s){return [.scroll(-8)]}
    if ["往上滚","向上滚动","上滑","向上翻页","上一页"].contains(s){return [.scroll(8)]}
    if shortcuts[s] != nil {return [.key(s)]}
    if ["读屏","总结屏幕","屏幕上有什么","总结当前页面"].contains(s){return [.inspect("概括屏幕主要内容，列出可见的操作。")]}
    for prefix in ["搜索","查一下","搜一下","帮我搜"] where s.hasPrefix(prefix) && s.count>prefix.count {
        return [.search(String(s.dropFirst(prefix.count)))]
    }
    for prefix in ["记一下","记下来","新建笔记"] where s.hasPrefix(prefix) && s.count>prefix.count {
        return [.note(String(s.dropFirst(prefix.count)))]
    }
    guard let (verb,value)=parse(s) else {return nil}
    switch verb {
    case "open":
        let dirs=["下载":"Downloads","下载文件夹":"Downloads","桌面":"Desktop","文稿":"Documents","图片":"Pictures"]
        if let dir=dirs[value] {return [.folder(FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(dir))]}
        return [.launch(try appURL(value))]
    case "click":return [.click(value)]
    default:
        guard value.utf16.count<=200,!value.unicodeScalars.contains(where:CharacterSet.controlCharacters.contains) else {throw Problem("每次仅支持 200 字以内的单行文字")}
        return [.type(value)]
    }
}
@MainActor
final class Assistant:ObservableObject {
    @Published var query=""
    @Published var message="告诉我想做什么，或选择下面的快捷任务。"
    @Published var busy=false
    @Published var plan:[Action]=[]
    @Published var hits:[Hit]=[]
    @Published var answer=""
    @Published var history:[String]=[]
    @Published var step = -1
    @Published var previous:NSRunningApplication?
    @Published var customModel:String?
    @Published var speak=false
    var work:Task<Void,Never>?
    var process:Process?
    var memory=""
    var last=""
    var selected:Hit?
    var owner:NSRunningApplication?
    let speaker=AVSpeechSynthesizer()
    var monitor:Any?
    func say(_ s:String){
        speaker.stopSpeaking(at:.immediate)
        guard speak else {return}
        let utterance=AVSpeechUtterance(string:s)
        utterance.voice=AVSpeechSynthesisVoice(language:"zh-CN")
        speaker.speak(utterance)
    }
    func reset(){
        plan=[]; hits=[]; answer=""; selected=nil; step = -1
    }
    func stop(){
        work?.cancel()
        if let p=process,p.isRunning {p.terminate()}
        speaker.stopSpeaking(at:.immediate)
        busy=false;reset();message="已停止，已发送的动作不会撤销。"
    }
    func run(_ body:@escaping @MainActor () async throws -> Void) {
        guard !busy else{return}
        busy=true
        work=Task {
            do {try await body()}
            catch {if !Task.isCancelled {message=error.localizedDescription;plan=[]}}
            if !Task.isCancelled {busy=false;step = -1}
        }
    }
    func read(){
        reset()
        run { [self] in
            message="正在读取主屏幕文字…"
            let list=try await scan()
            try Task.checkCancellation()
            hits=list
            message="找到 \(hits.count) 处文字 · 选中后预览点击目标"
        }
    }
    func choose(_ hit:Hit) {
        selected=hit;owner=previous;hits=[];plan=[.click(hit.title)]
        message="请确认点击位置 (\(Int(hit.point.x)), \(Int(hit.point.y)))"
    }
    func prepare(chat:Bool=false){
        guard !busy else{return}
        let input=query.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !input.isEmpty else{return}
        reset();owner=previous
        run { [self] in
            if chat || input.hasPrefix("问一下") || input.hasPrefix("问贾维斯") {
                message="正在本机思考…"
                let reply=try await infer(memory,question:input)
                try Task.checkCancellation()
                answer=reply;memory=String((input+" "+reply).suffix(550))
                message="本地回答 · 可继续追问";say(reply);return
            }
            let source=["再来一次","重复上次"].contains(input) ? last : input
            let segments=parts(source)
            guard (1...8).contains(segments.count) else {throw Problem("每次请安排 1 到 8 个动作。")}
            var result:[Action]=[]
            for s in segments {
                if let actions=try direct(s){result+=actions;continue}
                message="正在本机分析「\(s)」…"
                let response=try await infer(s)
                try Task.checkCancellation()
                guard let next=try direct(response) else {throw Problem("没理解「\(s)」，请换一种说法或选择问答。")}
                result+=next
            }
            if result.count==1,case .inspect(let q)=result[0] {try await describe(q);return}
            plan=result
            message="共 \(result.count) 步 · 请核对执行顺序"
            say("已准备好\(result.count)个动作，请确认。")
        }
    }
    func describe(_ q:String) async throws {
        message="正在本机阅读屏幕…"
        let list=try await scan()
        try Task.checkCancellation()
        guard !list.isEmpty else {throw Problem("未识别到屏幕文字。")}
        let text=list.map{$0.title}.joined(separator:" ")
        let reply=try await infer(text,question:q)
        try Task.checkCancellation()
        memory=String(text.prefix(450))+" "+String(reply.prefix(140))
        answer=reply;message="根据主屏幕文字总结 · 可以追问";say(reply)
    }
    func focus(_ app:NSRunningApplication?) async throws -> NSRunningApplication {
        try trusted()
        guard let app,!app.isTerminated,app.processIdentifier != getpid(),app.activate() else {throw Problem("请先切到目标应用，再回到贾维斯。")}
        try await Task.sleep(for:.milliseconds(400))
        guard app.isActive else {throw Problem("目标应用已切换，任务已暂停。")}
        return app
    }
    func execute(){
        let actions=plan
        guard !actions.isEmpty else{return}
        speaker.stopSpeaking(at:.immediate)
        run { [self] in
            var app=owner
            for (i,action) in actions.enumerated(){
                try Task.checkCancellation()
                step=i;message="第 \(i+1) 步 · "+action.label
                switch action {
                case .launch(let url):
                    app=try await NSWorkspace.shared.openApplication(at:url,configuration:.init())
                case .folder(let url):
                    guard NSWorkspace.shared.open(url) else {throw Problem("无法打开文件夹")}
                    app=NSRunningApplication.runningApplications(withBundleIdentifier:"com.apple.finder").first
                case .search(let text):
                    var parts=URLComponents(string:"https://www.bing.com/search")!
                    parts.queryItems=[URLQueryItem(name:"q",value:text)]
                    guard let url=parts.url,NSWorkspace.shared.open(url) else {throw Problem("无法打开浏览器")}
                    app=nil
                case .note(let text):
                    let file=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop/贾维斯笔记-\(UUID().uuidString.prefix(8)).txt")
                    try Data(text.utf8).write(to:file,options:.withoutOverwriting)
                    answer=file.lastPathComponent
                case .inspect(let q):try await describe(q)
                case .click(let name):
                    try trusted()
                    if let a=app { _=try await focus(a) }
                    let first=try await scan()
                    let expected=try selected ?? target(name,hits:first)
                    try await Task.sleep(for:.milliseconds(200))
                    let now=try target(name,hits:await scan())
                    guard hypot(now.point.x-expected.point.x,now.point.y-expected.point.y)<5 else {throw Problem("位置变化，已取消点击。")}
                    try Task.checkCancellation()
                    let mouse=NSPoint(x:now.point.x,y:CGDisplayBounds(CGMainDisplayID()).height-now.point.y)
                    guard !NSApp.windows.contains(where:{$0.isVisible && $0.frame.contains(mouse)}) else {throw Problem("请把贾维斯移出目标区域，再试一次。")}
                    for kind in [CGEventType.leftMouseDown,.leftMouseUp] {
                        CGEvent(mouseEventSource:nil,mouseType:kind,mouseCursorPosition:now.point,mouseButton:.left)?.post(tap:.cghidEventTap)
                    }
                case .type(let text):
                    let a=try await focus(app)
                    for char in text {
                        try Task.checkCancellation()
                        let units=Array(String(char).utf16)
                        for down in [true,false] {
                            let e=CGEvent(keyboardEventSource:nil,virtualKey:0,keyDown:down)
                            e?.keyboardSetUnicodeString(stringLength:units.count,unicodeString:units)
                            e?.postToPid(a.processIdentifier)
                        }
                    }
                case .key(let name):
                    let a=try await focus(app)
                    guard let code=shortcuts[name] else {throw Problem("未知快捷键")}
                    for down in [true,false] {
                        let e=CGEvent(keyboardEventSource:nil,virtualKey:code,keyDown:down)
                        e?.flags = .maskCommand;e?.postToPid(a.processIdentifier)
                    }
                case .scroll(let count):
                    let a=try await focus(app)
                    CGEvent(scrollWheelEvent2Source:nil,units:.line,wheelCount:1,wheel1:count,wheel2:0,wheel3:0)?.postToPid(a.processIdentifier)
                }
                try await Task.sleep(for:.milliseconds(650))
            }
            if !["再来一次","重复上次"].contains(query){last=query}
            history=Array(([last]+history.filter{$0 != last}).filter{!$0.isEmpty}.prefix(5))
            plan=[];selected=nil
            message="已发送 \(actions.count) 个动作，请检查结果。"
            if answer.isEmpty {say(message)}
        }
    }
}
