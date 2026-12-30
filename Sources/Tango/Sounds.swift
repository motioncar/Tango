import AppKit

/// 界面音效：0=关 1=轻 2=正常。用系统自带音效资源，不捆绑音频文件。
enum AppSound {
    case toggleOn
    case toggleOff
    case capture
    case pin
    case trash
}

enum SoundCenter {
    static func play(_ s: AppSound) {
        let level = Prefs.shared.uiSound
        guard level > 0 else { return }
        let name: String
        switch s {
        case .toggleOn: name = "Tink"
        case .toggleOff: name = "Pop"
        case .capture: name = "Morse"
        case .pin: name = "Blow"
        case .trash: name = "Sosumi"
        }
        guard let sound = NSSound(named: NSSound.Name(name)) else { return }
        sound.volume = level == 1 ? 0.25 : 0.7
        sound.play()
    }
}
