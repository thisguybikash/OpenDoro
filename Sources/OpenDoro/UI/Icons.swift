/// The app's icons: Apple's SF Symbols, so OpenDoro looks like the rest of the Mac.
/// Views name an icon by what it's for; `symbol` is the SF Symbol drawn for it.
enum Icon: CaseIterable {
    // Navigation
    case chevronRight, chevronLeft, chevronUp, chevronDown, more, plus, minus, close, closeFill, fullScreen
    // Timer
    case hourglass, play, pause, stop, swap, playCircle, next, cycle, reset, target, coffee, sofa, clock, sliders
    // Tags and statistics
    case bookmark, pin, tag, fire, list, table, chart, fileText, calendar, calendarAdd
    // Settings
    case settings, keyboard, command, help, info, terminal, folder, power, appWindow, menuBar, sun, eyeOff,
         palette, text, screen, bell, musicNote, quote, volumeLow, volumeHigh, lock, shield, apps, globe
    // About
    case code, bug, feedback
    // Notices
    case success, alert

    var symbol: String {
        switch self {
        case .chevronRight: return "chevron.right"
        case .chevronLeft: return "chevron.left"
        case .chevronUp: return "chevron.up"
        case .chevronDown: return "chevron.down"
        case .more: return "ellipsis"
        case .plus: return "plus"
        case .minus: return "minus"
        case .close: return "xmark"
        case .closeFill: return "xmark.circle.fill"
        case .fullScreen: return "arrow.up.left.and.arrow.down.right"
        case .hourglass: return "hourglass"
        case .play: return "play"
        case .pause: return "pause"
        case .stop: return "stop.fill"
        case .swap: return "arrow.left.arrow.right"
        case .playCircle: return "play.circle"
        case .next: return "forward.end"
        case .cycle: return "repeat"
        case .reset: return "arrow.counterclockwise"
        case .target: return "target"
        case .coffee: return "cup.and.saucer"
        case .sofa: return "sofa"
        case .clock: return "clock"
        case .sliders: return "slider.horizontal.3"
        case .bookmark: return "bookmark"
        case .pin: return "pin"
        case .tag: return "tag"
        case .fire: return "flame"
        case .list: return "list.bullet"
        case .table: return "tablecells"
        case .chart: return "chart.bar"
        case .fileText: return "doc.text"
        case .calendar: return "calendar"
        case .calendarAdd: return "calendar.badge.plus"
        case .settings: return "gearshape"
        case .keyboard: return "keyboard"
        case .command: return "command"
        case .help: return "questionmark.circle"
        case .info: return "info.circle"
        case .terminal: return "terminal"
        case .folder: return "folder"
        case .power: return "power"
        case .appWindow: return "macwindow"
        case .menuBar: return "menubar.rectangle"
        case .sun: return "sun.max"
        case .eyeOff: return "eye.slash"
        case .palette: return "paintpalette"
        case .text: return "textformat"
        case .screen: return "display"
        case .bell: return "bell"
        case .musicNote: return "music.note"
        case .quote: return "quote.opening"
        case .volumeLow: return "speaker.wave.1"
        case .volumeHigh: return "speaker.wave.3"
        case .lock: return "lock"
        case .shield: return "shield"
        case .apps: return "square.grid.2x2"
        case .globe: return "globe"
        case .code: return "chevron.left.forwardslash.chevron.right"
        case .bug: return "ladybug"
        case .feedback: return "bubble.left.and.bubble.right"
        case .success: return "checkmark.circle"
        case .alert: return "exclamationmark.circle"
        }
    }
}
