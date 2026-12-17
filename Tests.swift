import SwiftUI
@main struct Tests {
    @MainActor static func main() async throws {
        precondition(parse("输入你好")?.1 == "你好")
        precondition(parse("执行任意命令") == nil)
        let url=try appURL("计算器")
        precondition(url.lastPathComponent=="Calculator.app")
        let hit=Hit(title:"保存",point:.zero)
        precondition((try? target("保存",hits:[hit,hit]))==nil)
        precondition((try? target("保存",hits:[hit]))?.title=="保存")
        print("PASS: parser, app lookup, ambiguity")
        let actions=try parts("贾维斯，先打开计算器，然后打开日历。").compactMap{try direct($0)?.first}
        precondition(actions.count==2)
        let a=Assistant()
        a.query="打开计算器，然后打开日历"
        a.prepare()
        await a.work?.value
        precondition(a.plan.count==2)
        a.stop()
        precondition(a.plan.isEmpty && !a.busy)
        for command in ["向下滚动","打开下载文件夹","记一下复习中文","新建文档","总结屏幕","搜索中文学习"] {
            let action=try direct(command)
            precondition(action?.count==1)
        }
        print("PASS: multistep planning, cancellation, actions")
        if !CommandLine.arguments.contains("--skip-ocr") {
        let size = CGSize(width:500,height:120)
        let image = NSImage(size:size)
        image.lockFocus()
        NSColor.white.setFill()
        NSRect(origin:.zero,size:size).fill()
        ("Save Document" as NSString).draw(at:NSPoint(x:30,y:28),withAttributes:[.font:NSFont.systemFont(ofSize:48),.foregroundColor:NSColor.black])
        image.unlockFocus()
        let hits = try recognize(image.cgImage(forProposedRect:nil,context:nil,hints:nil)!,size:size)
        let save = try target("Save",hits:hits)
        precondition(save.point.x > 30 && save.point.x < 450)
        print("PASS: OCR",save.title,save.point)
        }
        if CommandLine.arguments.contains("--model") {
            let assistant=Assistant()
            for text in ["帮我启动一下计算器","帮我按一下保存按钮","帮我打出你好世界"] {
                let output=try await assistant.infer(text)
                print(text,"=>",output)
                guard parse(output) != nil else {throw Problem("解析失败")}
            }
        }
    }
}
