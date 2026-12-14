import SwiftUI

enum SidebarSection: String, CaseIterable, Identifiable, Hashable {
  case general
  case display
  case video
  case inputAudio
  case networkSystem
  case devices
  case apps

  var id: String { rawValue }

  static let settingsGroup: [SidebarSection] = [.general, .display, .video, .inputAudio, .networkSystem]
  static let clientGroup: [SidebarSection] = [.devices, .apps]

  var symbolName: String {
    switch self {
    case .general: return "gearshape.fill"
    case .display: return "sun.max.fill"
    case .video: return "film.fill"
    case .inputAudio: return "magicmouse.fill"
    case .networkSystem: return "network"
    case .devices: return "ipad.and.iphone"
    case .apps: return "square.stack.3d.up.fill"
    }
  }

  var badgeTint: Color {
    switch self {
    case .general: return .gray
    case .display: return .blue
    case .video: return .cyan
    case .inputAudio: return .orange
    case .networkSystem: return .blue
    case .devices: return .blue
    case .apps: return .indigo
    }
  }
}

enum NavigationRoute: Equatable, Hashable {
  case section(SidebarSection)
  case softwareUpdate
  case hostAutomation
  case deviceDetail(String)
  case logs
  case telemetry

  var parentSection: SidebarSection {
    switch self {
    case .section(let sec): return sec
    case .softwareUpdate, .hostAutomation: return .general
    case .deviceDetail: return .devices
    case .logs, .telemetry: return .networkSystem
    }
  }
}

// 单一语言数据源：语言枚举 + 外置语言包消费。
// 顺序即界面语言菜单顺序 —— 简体中文排第一且为默认。
enum AppLanguage: String, CaseIterable, Identifiable {
  case zh = "zh"
  case ko = "ko"
  case en = "en"

  var id: String { rawValue }

  var displayName: String {
    switch self {
    case .zh: return "简体中文"
    case .ko: return "한국어"
    case .en: return "English"
    }
  }

  static let defaultLanguage: AppLanguage = .zh
  static let defaultRawValue: String = defaultLanguage.rawValue

  init(locale raw: String?) {
    let value = (raw ?? "").lowercased()
    if value.hasPrefix("ko") { self = .ko }
    else if value.hasPrefix("en") { self = .en }
    else if value.hasPrefix("zh") { self = .zh }
    else { self = .defaultLanguage }
  }
}

// 外置语言包：Contents/Resources/local/<lang>.json。
// 加新语言 = 丢一份 json + 在 AppLanguage 加一个 case（枚举是编译期的，无法运行时扫描目录）。
// 缺 key 一律回退英文原文，保证上游新增文案在未翻译时仍可读、不崩。
private struct LanguagePack: Decodable {
  let strings: [String: String]
  /// 配置 key -> 中文显示名。缺省时为空，行为退回原始 key。
  let overrideNames: [String: String]?
  let sectionKeywords: [String: [String]]
}

private enum LanguagePackStore {
  static let separator: Character = "\u{1f}"
  static var cache: [String: LanguagePack] = [:]
  static var overrideReverseCache: [String: [String: String]] = [:]

  static func load(_ lang: String) -> LanguagePack? {
    if let cached = cache[lang] { return cached }
    guard let url = Bundle.main.url(
      forResource: lang, withExtension: "json", subdirectory: "local"
    ) else { return nil }
    guard let data = try? Data(contentsOf: url),
          let pack = try? JSONDecoder().decode(LanguagePack.self, from: data)
    else { return nil }
    cache[lang] = pack
    return pack
  }

  static func lookup(_ ko: String, _ en: String, lang: String) -> String? {
    guard let pack = load(lang) else { return nil }
    return pack.strings[ko + String(separator) + en]
  }

  static func keywords(_ section: String, lang: String) -> [String]? {
    guard let pack = load(lang) else { return nil }
    return pack.sectionKeywords[section]
  }

  static func overrideName(_ key: String, lang: String) -> String? {
    guard let pack = load(lang) else { return nil }
    return pack.overrideNames?[key]
  }

  /// 中文显示名 -> 原始配置 key。仅整串精确匹配才反解，输入中间态原样保留。
  static func canonicalOverrideKey(_ display: String, lang: String) -> String? {
    guard let pack = load(lang), let names = pack.overrideNames else { return nil }
    if overrideReverseCache[lang] == nil {
      var reverse: [String: String] = [:]
      for (key, name) in names { reverse[name] = key }
      overrideReverseCache[lang] = reverse
    }
    return overrideReverseCache[lang]?[display]
  }
}

struct L10n {
  let language: AppLanguage
  var isKo: Bool { language == .ko }

  init(locale: String) {
    self.language = AppLanguage(locale: locale)
  }

  init(language: AppLanguage) {
    self.language = language
  }

  // 两参，与上游完全一致；中文不内联，查外置包。
  func pick(_ ko: String, _ en: String) -> String {
    switch language {
    case .ko: return ko
    case .en: return en
    case .zh: return LanguagePackStore.lookup(ko, en, lang: "zh") ?? en
    }
  }

  /// 配置 key 的显示名：中文用别名，其余语言与未收录的 key 一律原样。
  /// 只影响界面显示，不参与落盘。
  func overrideName(_ key: String) -> String {
    guard language == .zh else { return key }
    return LanguagePackStore.overrideName(key, lang: "zh") ?? key
  }

  /// 手填输入框的显示名 -> 落盘 key。未整串命中别名时保持用户输入。
  func canonicalOverrideKey(_ display: String) -> String {
    guard language == .zh else { return display }
    return LanguagePackStore.canonicalOverrideKey(display, lang: "zh") ?? display
  }

  func sectionTitle(_ section: SidebarSection) -> String {
    switch section {
    case .general: return pick("일반", "General")
    case .display: return pick("디스플레이", "Displays")
    case .video: return pick("화질 및 인코더", "Video & Encoder")
    case .inputAudio: return pick("입력 및 오디오", "Input & Audio")
    case .networkSystem: return pick("네트워크 및 로그", "Network & Logs")
    case .devices: return pick("연결된 기기", "Devices")
    case .apps: return pick("스트리밍 앱", "Applications")
    }
  }

  func sectionKeywords(_ section: SidebarSection) -> [String] {
    // 中文关键词从外置包读；ko/en 沿用上游内联数组。
    let key: String
    switch section {
    case .general: key = "general"
    case .display: key = "display"
    case .video: key = "video"
    case .inputAudio: key = "inputAudio"
    case .networkSystem: key = "networkSystem"
    case .devices: key = "devices"
    case .apps: key = "apps"
    }
    if language == .zh, let fromPack = LanguagePackStore.keywords(key, lang: "zh") {
      return fromPack
    }
    switch section {
    case .general:
      return ["일반", "언어", "한국어", "호스트", "이름", "로그인", "시동", "권한", "화면 기록", "손쉬운 사용", "원격 입력", "소프트웨어 업데이트", "자동 업데이트", "베타 업데이트", "버전", "업데이트", "재시작", "자동화", "준비 명령어", "상태 명령어", "서버 명령어", "포커스", "인증서", "경로", "프리릴리스", "general", "language", "login", "permission", "accessibility", "screen", "software update", "automatic updates", "beta updates", "version", "update", "automation", "focus", "cert"]
    case .display:
      return ["디스플레이", "모니터", "가상", "해상도", "레티나", "hidpi", "배율", "배치", "덮개", "클램셸", "hdr", "일시정지", "원격 모니터", "대체 해상도", "고급", "display", "retina", "scale", "lid", "clamshell", "fallback"]
    case .video:
      return ["화질", "인코더", "인코딩", "스펙", "비디오", "비트레이트", "hevc", "av1", "h264", "4:4:4", "hdr", "프레임", "fps", "fec", "videotoolbox", "소프트웨어", "cabac", "cavlc", "qp", "스레드", "프리셋", "페이싱", "고급", "video", "bitrate", "encoder", "spec"]
    case .inputAudio:
      return ["입력", "오디오", "사운드", "트랙패드", "팜 리젝션", "손바닥", "스크롤", "관성", "펜슬", "pencil", "키보드", "마우스", "키 반복", "바인딩", "opus", "ac3", "eac3", "돌비", "싱크", "input", "audio", "scroll", "palm"]
    case .networkSystem:
      return ["네트워크", "검색", "bonjour", "페어링", "포트", "upnp", "암호화", "lan", "wan", "ipv6", "바인딩", "외부 ip", "타임아웃", "패킷", "세션 기록", "이력", "로그", "통계", "고급", "network", "discovery", "port", "encryption", "log", "history"]
    case .devices:
      return ["기기", "클라이언트", "페어링", "pin", "아이패드", "권한", "절전", "명령어", "연결 해제", "덮어쓰기", "override", "device", "client", "pair", "sleep", "ipad"]
    case .apps:
      return ["앱", "애플리케이션", "선택", "불러오기", "데스크톱", "게임", "명령어", "steam", "스팀", "동기화", "덮어쓰기", "app", "desktop"]
    }
  }
}
