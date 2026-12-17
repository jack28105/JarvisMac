import AVFoundation
import Speech
import SwiftUI

@MainActor
final class Voice: ObservableObject {
    enum Phase { case ready, permission, listening, finishing }
    @Published var phase = Phase.ready
    private let engine = AVAudioEngine()
    private var recognizer:SFSpeechRecognizer?
    private var task:SFSpeechRecognitionTask?
    private var request:SFSpeechAudioBufferRecognitionRequest?
    private var installed=false
    private var id=UUID()
    private var timer:Task<Void,Never>?
    private var received=false
    var active:Bool { phase != .ready }

    func cancel() {
        id=UUID()
        timer?.cancel()
        releaseMic()
        task?.cancel()
        task=nil
        request=nil
        recognizer=nil
        phase = .ready
    }
    private func releaseMic() {
        if engine.isRunning {engine.stop()}
        if installed {
            engine.inputNode.removeTap(onBus:0)
            installed=false
        }
        request?.endAudio()
    }
    func finish(_ model:Assistant) {
        guard phase == .listening else {return}
        phase = .finishing
        releaseMic()
        model.message="正在整理语音…"
        timer?.cancel()
        timer=Task {
            do {try await Task.sleep(for:.seconds(2))} catch {return}
            complete(model)
        }
    }
    private func complete(_ model:Assistant) {
        model.message=received ? "已转成文字，请核对后预览动作。" : "没有识别到普通话，请靠近麦克风重试。"
        cancel()
    }
    func begin(_ model:Assistant) async {
        guard !active,!model.busy else {return}
        phase = .permission
        model.reset()
        model.hits=[]
        model.message="正在检查普通话离线识别和麦克风权限…"
        let token=id
        received=false
        let allowed = await AVCaptureDevice.requestAccess(for:.audio)
        guard token==id else {return}
        guard allowed else {
            model.message="请在系统设置 → 隐私与安全性 → 麦克风中允许 贾维斯。"
            cancel()
            return
        }
        let status = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning:$0) }
        }
        guard token==id else {return}
        guard status == .authorized else {
            model.message="请在系统设置 → 隐私与安全性 → 语音识别中允许 贾维斯。"
            cancel()
            return
        }
        guard let r=SFSpeechRecognizer(locale:Locale(identifier:"zh-CN")), r.supportsOnDeviceRecognition else {
            model.message="普通话离线识别不可用。请在系统设置 → 键盘 → 听写中添加普通话并等待语言包下载。"
            cancel()
            return
        }
        recognizer=r
        let req=SFSpeechAudioBufferRecognitionRequest()
        req.requiresOnDeviceRecognition=true
        req.shouldReportPartialResults=true
        req.contextualStrings=["贾维斯","打开计算器","点击","输入","微信","备忘录","浏览器"]
        request=req
        let node=engine.inputNode
        let format=node.outputFormat(forBus:0)
        guard format.sampleRate>0,format.channelCount>0 else {
            model.message="没有可用麦克风。"
            cancel()
            return
        }
        task=r.recognitionTask(with:req){ [weak self] result,error in
            let transcript=result?.bestTranscription.formattedString
            let final=result?.isFinal ?? false
            Task { @MainActor in
                guard let self,self.id==token else {return}
                if let text=transcript,!text.isEmpty {
                    self.received=true
                    model.query=text
                }
                if final || error != nil {
                    self.complete(model)
                    if let error,!self.received {model.message="离线识别失败 · "+error.localizedDescription}
                }
            }
        }
        node.installTap(onBus:0,bufferSize:1024,format:format) { buffer,_ in req.append(buffer) }
        installed=true
        do {
            engine.prepare()
            try engine.start()
            phase = .listening
            model.message="正在听普通话 · 说完点「结束」 · 最长 30 秒"
            timer=Task {
                do {try await Task.sleep(for:.seconds(30))} catch {return}
                finish(model)
            }
        } catch {
            model.message=error.localizedDescription
            cancel()
        }
    }
}
