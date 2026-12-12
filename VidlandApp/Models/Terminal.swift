import Foundation
import SwiftUI

/// 一个大应用内的四个分区。进入时选择分区，分区之间切换不再校验。
enum Zone: String, CaseIterable, Identifiable {
    case civic
    case authority
    case naturalization
    case vault

    var id: String { rawValue }

    var title: String {
        switch self {
        case .civic:           return "公民区"
        case .authority:       return "管理区"
        case .naturalization:  return "归化区"
        case .vault:           return "影像库"
        }
    }

    var subtitle: String {
        switch self {
        case .civic:           return "申请 · 安检 · 核验"
        case .authority:       return "审核 · 签发 · 审计"
        case .naturalization:  return "归化流程与影像"
        case .vault:           return "加密影像沙箱"
        }
    }

    var symbol: String {
        switch self {
        case .civic:           return "building.columns"
        case .authority:       return "book.closed"
        case .naturalization:  return "person.badge.key"
        case .vault:           return "lock.shield"
        }
    }

    var tint: Color {
        switch self {
        case .civic:           return Color(hex: 0xC9A763)
        case .authority:       return Color(hex: 0xE8D39E)
        case .naturalization:  return Color(hex: 0x7FB49A)
        case .vault:           return Color(hex: 0x6FA8C7)
        }
    }

    /// 该分区包含的终端页面。影像库为原生视图，不走 WebView。
    var terminals: [Terminal] {
        switch self {
        case .civic:          return [.portal, .border, .entry, .interior]
        case .authority:      return [.chancellery, .audit]
        case .naturalization: return [.naturalize]
        case .vault:          return []
        }
    }
}

/// 单个 Web 终端。
enum Terminal: String, CaseIterable, Identifiable {
    case portal
    case border
    case entry
    case interior
    case chancellery
    case audit
    case naturalize
    case idgen

    var id: String { rawValue }

    var file: String {
        switch self {
        case .portal:      return "index.html"
        case .border:      return "border.html"
        case .entry:       return "entry.html"
        case .interior:    return "interior.html"
        case .chancellery: return "admin.html"
        case .audit:       return "audit.html"
        case .naturalize:  return "naturalization.html"
        case .idgen:       return "idgen/index.html"
        }
    }

    var path: String { "/\(file)" }

    var title: String {
        switch self {
        case .portal:      return "政务门户"
        case .border:      return "入境安检"
        case .entry:       return "入境核验"
        case .interior:    return "境内安检"
        case .chancellery: return "中央登记"
        case .audit:       return "访问审计"
        case .naturalize:  return "归化登记"
        case .idgen:       return "证件制发"
        }
    }

    var subtitle: String {
        switch self {
        case .portal:      return "申请与登记"
        case .border:      return "边境审查"
        case .entry:       return "入境裁定"
        case .interior:    return "境内查验"
        case .chancellery: return "审核与签发"
        case .audit:       return "授权与台账"
        case .naturalize:  return "流程 · 文档 · 宣誓"
        case .idgen:       return "证件制发 · 验真"
        }
    }

    var symbol: String {
        switch self {
        case .portal:      return "building.columns"
        case .border:      return "shield.checkered"
        case .entry:       return "person.badge.key"
        case .interior:    return "magnifyingglass"
        case .chancellery: return "book.closed"
        case .audit:       return "lock.shield"
        case .naturalize:  return "scroll"
        case .idgen:       return "person.badge.print"
        }
    }

    var tint: Color {
        switch self {
        case .portal:      return Color(hex: 0xC9A763)
        case .border:      return Color(hex: 0x6FA8C7)
        case .entry:       return Color(hex: 0x7FB49A)
        case .interior:    return Color(hex: 0xA88FC7)
        case .chancellery: return Color(hex: 0xE8D39E)
        case .audit:       return Color(hex: 0xB0B7C4)
        case .naturalize:  return Color(hex: 0x7FB49A)
        case .idgen:       return Color(hex: 0xE8D39E)
        }
    }
}

/// 单应用固定本地端口。四个分区共用同一端口与同一份登记册。
enum AppConfigPort {
    static let local = 17431
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }
}
