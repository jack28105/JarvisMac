import SwiftUI
import AVFoundation
import UniformTypeIdentifiers

struct Panel:View {
    @StateObject var model=Assistant()
    @StateObject var voice=Voice()
    @State private var mini=false
    @State private var hotkey:Any?
    @State private var localKey:Any?
    @State private var dictating=false
    let green=Color(red:0.03,green:0.49,blue:0.40)
    var locked:Bool {model.busy || voice.active}
    func stop(){
        dictating=false
        voice.cancel()
        model.stop()
    }
    func microphone(){
        if voice.phase == .listening {voice.finish(model);return}
        guard !locked else {return}
        model.speaker.stopSpeaking(at:.immediate)
        model.reset()
        dictating=true
        Task {await voice.begin(model)}
    }
    func example(_ text:String){
        model.reset()
        model.query=text
        model.prepare()
    }
    var voiceButton: some View {
        Button(action:microphone) {
            Image(systemName:voice.active ? "stop.fill":"mic.fill")
                .font(.system(size:19,weight:.semibold))
                .frame(width:44,height:44).foregroundStyle(.white)
                .background(voice.active ? Color.red:green,in:Circle())
        }.buttonStyle(.plain).help(voice.active ? "结束语音":"普通话语音 ⇧⌘M")
        .keyboardShortcut("m",modifiers:[.command,.shift])
        .disabled(model.busy || voice.phase == .permission || voice.phase == .finishing)
    }
    var settings: some View {
        Menu {
            Toggle("语音播报",isOn:$model.speak)
            Button("选择本地千问 GGUF…"){
                let picker=NSOpenPanel()
                picker.allowedContentTypes=[UTType(filenameExtension:"gguf") ?? .data]
                if picker.runModal() == .OK {model.customModel=picker.url?.path}
            }
            Button("恢复内置千问"){model.customModel=nil}
            Divider()
            Button("清空本次记录"){
                model.reset();model.memory="";model.history=[];model.last="";model.query="";model.message="已清空本次记录"
            }
            Text("成龙叶 · 贾维斯 1.0")
        } label:{Image(systemName:"slider.horizontal.3")}
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().disabled(locked)
    }
    var header:some View {
        HStack(spacing:12) {
            Image(systemName:"waveform").font(.title2.bold()).foregroundStyle(.white)
                .frame(width:40,height:40).background(green.gradient,in:RoundedRectangle(cornerRadius:14))
            VStack(alignment:.leading,spacing:3) {
                Text("贾维斯").font(.title2.bold())
                Text("成龙叶  /  " + (model.customModel.map{URL(fileURLWithPath:$0).lastPathComponent} ?? "千问 0.5B · 本机推理")).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Button {model.speak.toggle();if !model.speak {model.speaker.stopSpeaking(at:.immediate)}} label:{
                Image(systemName:model.speak ? "speaker.wave.2.fill":"speaker.slash")
            }.help("语音播报")
            settings
            Button{mini=true} label:{Image(systemName:"arrow.down.right.and.arrow.up.left")}.help("收起为悬浮球")
        }.buttonStyle(.plain)
    }
    var editor:some View {
        VStack(alignment:.leading,spacing:12) {
            TextField("试试「打开计算器，然后打开日历」",text:$model.query,axis:.vertical)
                .lineLimit(2...4).textFieldStyle(.plain).font(.system(size:16))
                .disabled(locked).onChange(of:model.query){if !model.busy {model.reset()}}
            HStack {
                voiceButton
                Text(voice.active ? "点一下结束":"语音").font(.callout).foregroundStyle(.secondary)
                Spacer()
                if locked || model.speaker.isSpeaking {
                    Button("停止  Esc"){stop()}.tint(.red).buttonStyle(.borderedProminent)
                } else {
                    Button("问答"){model.prepare(chat:true)}.disabled(model.query.isEmpty)
                    Button("预览任务"){model.prepare()}.buttonStyle(.borderedProminent).disabled(model.query.isEmpty)
                }
            }.controlSize(.large)
        }.padding(16).background(.background,in:RoundedRectangle(cornerRadius:18))
        .overlay(RoundedRectangle(cornerRadius:18).stroke(green.opacity(0.22)))
    }
    var tools:some View {
        HStack {
            Button("读屏",systemImage:"viewfinder"){model.read()}
            Button("总结屏幕",systemImage:"text.alignleft"){example("总结屏幕")}
            Button("多步示例",systemImage:"list.number"){example("打开计算器，然后打开日历")}
            Spacer()
            Menu("最近任务"){
                ForEach(model.history,id:\.self){item in Button(item){model.query=item}}
            }.fixedSize().disabled(model.history.isEmpty)
        }.disabled(locked)
    }
    var details:some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                if locked {ProgressView().controlSize(.small)}
                Text(model.message).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }
            if !model.plan.isEmpty {
                ScrollView {
                    VStack(alignment:.leading,spacing:8){
                        ForEach(model.plan.indices,id:\.self){i in
                            HStack {
                                Image(systemName:i < model.step ? "checkmark.circle.fill":"\(i+1).circle.fill").foregroundStyle(green)
                                Text(model.plan[i].label).fixedSize(horizontal:false,vertical:true)
                            }.fontWeight(i==model.step ? .bold:.regular)
                        }
                    }.frame(maxWidth:.infinity,alignment:.leading)
                }.frame(height:min(CGFloat(model.plan.count*34+12),170))
                if !locked {
                    HStack {
                        Text("初始目标 · "+(model.owner?.localizedName ?? "待指定")).foregroundStyle(.secondary)
                        Spacer()
                        Button("取消"){model.reset();model.message="任务已取消"}
                        Button("确认执行"){model.execute()}.buttonStyle(.borderedProminent)
                    }.controlSize(.large)
                }
            }
            if !model.answer.isEmpty {
                ScrollView {Text(model.answer).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)}.frame(maxHeight:130)
            }
            if !model.hits.isEmpty {
                ScrollView {
                    LazyVStack(alignment:.leading){
                        ForEach(model.hits.indices,id:\.self){i in
                            Button(model.hits[i].title){model.choose(model.hits[i])}
                        }
                    }
                }.frame(height:160)
            }
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
    var body:some View {
        Group {
            if mini {
                HStack(spacing:10){
                    if model.busy {Button("停止"){stop()}.tint(.red).buttonStyle(.borderedProminent)}
                    else {voiceButton}
                    Button {mini=false} label:{Image(systemName:"arrow.up.left.and.arrow.down.right")}.buttonStyle(.plain).help("展开贾维斯")
                }.padding(10)
            } else {
                VStack(alignment:.leading,spacing:16) {
                    header
                    editor
                    tools
                    details
                }.padding(20).frame(width:500)
            }
        }.background(green.opacity(0.045)).tint(green)
        .onChange(of:voice.phase){
            if voice.phase == .ready,dictating {
                dictating=false;mini=false
                if model.message.hasPrefix("已转成文字") {model.prepare()}
            }
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.didActivateApplicationNotification)){ note in
            if let app=note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,app.processIdentifier != getpid(),app.activationPolicy == .regular {
                model.previous=app
            }
        }
        .onAppear {
            NSApp.activate(ignoringOtherApps:true)
            if let w=NSApp.windows.first(where:{$0.canBecomeKey}) {
                w.level = .floating;w.isMovableByWindowBackground=true
                w.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary]
            }
            hotkey=NSEvent.addGlobalMonitorForEvents(matching:.keyDown){e in
                if e.keyCode==53 {Task{@MainActor in if locked || model.speaker.isSpeaking {stop()}}}
            }
            localKey=NSEvent.addLocalMonitorForEvents(matching:.keyDown){e in
                if e.keyCode==53 && (locked || model.speaker.isSpeaking){stop();return nil}
                return e
            }
        }
        .onDisappear {
            stop()
            if let h=hotkey {NSEvent.removeMonitor(h)}
            if let h=localKey {NSEvent.removeMonitor(h)}
        }
    }
}
#if !TEST
@main struct Jarvis:App {
    var body:some Scene {
        Window("贾维斯",id:"main"){Panel()}.windowStyle(.hiddenTitleBar).windowResizability(.contentSize).defaultPosition(.center)
    }
}
#endif
