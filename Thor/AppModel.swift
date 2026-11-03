//
//  AppModel.swift
//  Thor
//
//  Created by AlvinZhu on 4/18/16.
//  Copyright © 2016 AlvinZhu. All rights reserved.
//

import Cocoa
import MASShortcut
import Carbon.HIToolbox
import OSLog

@available(macOS 11.0, *)
extension Logger {
    static let app = Logger(subsystem: Bundle.main.bundleIdentifier!, category: "app")
    static let shortcut = Logger(subsystem: Bundle.main.bundleIdentifier!, category: "shortcut")
}

class AppModel: NSObject {

    let appBundleURL: URL
    let appDisplayName: String
    var shortcut: MASShortcut?

    /// 目标是否为应用包；文件和文件夹走「默认程序打开」逻辑
    var isApplication: Bool {
        return appBundleURL.pathExtension == "app"
    }

    private enum InfoKeys: String {
        case appBundleURL, appDisplayName, shortcut, bookmark
    }

    /// 图标缓存：按目标 URL 缓存已缩放的图标，避免列表滚动时反复读磁盘
    /// NSCache 线程安全，且在系统内存紧张时自动淘汰，无需手动清理
    private static let iconCache: NSCache<NSURL, NSImage> = {
        let cache = NSCache<NSURL, NSImage>()
        cache.countLimit = 200
        return cache
    }()

    var icon: NSImage? {
        let cacheKey = appBundleURL as NSURL
        if let cached = AppModel.iconCache.object(forKey: cacheKey) {
            return cached
        }

        var image: NSImage?

        if isApplication, let bundle = Bundle(url: appBundleURL) {
            if let iconFileName = (bundle.infoDictionary?["CFBundleIconFile"]) as? String,
               let iconFilePath = bundle.pathForImageResource(iconFileName) {
                image = NSImage(contentsOfFile: iconFilePath)
            } else if let iconName = (bundle.infoDictionary?["CFBundleIconName"]) as? String,
                      let icon = bundle.image(forResource: iconName) {
                // 复制后再改尺寸，避免污染 bundle 的共享缓存图像
                image = icon.copy() as? NSImage
            }
        } else {
            // 文件/文件夹使用系统图标（打开方式、Finder 图标）
            image = (NSWorkspace.shared.icon(forFile: appBundleURL.path).copy() as? NSImage)
        }

        guard let iconImage = image else {
            return nil
        }

        // 只改逻辑尺寸，保留原始分辨率，Retina 屏上图标依然清晰
        iconImage.size = NSSize(width: 36, height: 36)

        AppModel.iconCache.setObject(iconImage, forKey: cacheKey)
        return iconImage
    }

    init?(url: URL) {
        let path = url.path
        guard FileManager.default.fileExists(atPath: path) else {
            return nil
        }

        if url.pathExtension == "app" {
            guard let bundle = Bundle(url: url) else { return nil }
            self.appBundleURL = bundle.bundleURL
            let info = bundle.infoDictionary
            self.appDisplayName = (info?["CFBundleDisplayName"] as? String)
                ?? (info?["CFBundleName"] as? String)
                ?? url.deletingPathExtension().lastPathComponent
        } else {
            // 文件或文件夹：直接以 URL 为目标
            self.appBundleURL = url
            self.appDisplayName = url.lastPathComponent
        }
    }

    init?(dict: NSDictionary) {
        // 注意：不能校验文件是否存在——外置盘未挂载时如果丢弃条目，
        // 随后的保存会把配置重写，导致快捷键绑定永久丢失
        guard let appBundle = dict.object(forKey: InfoKeys.appBundleURL.rawValue) as? String,
              let bundleURL = URL(string: appBundle),
              let displayName = dict.object(forKey: InfoKeys.appDisplayName.rawValue) as? String,
              let shortcut = dict.object(forKey: InfoKeys.shortcut.rawValue) as? MASShortcut else {
            if #available(macOS 11.0, *) {
                Logger.app.error("invalid app: \(dict)")
            }
            return nil
        }

        self.appBundleURL = bundleURL
        self.appDisplayName = displayName
        self.shortcut = shortcut
    }

    init?(jsonValue: [String: String]) {
        // 注意：不能校验文件是否存在——外置盘未挂载时如果丢弃条目，
        // 随后的保存会把配置重写，导致快捷键绑定永久丢失
        guard let appBundle = jsonValue[InfoKeys.appBundleURL.rawValue],
              let bundleURL = URL(string: appBundle),
              let displayName = jsonValue[InfoKeys.appDisplayName.rawValue],
              let shortcutString = jsonValue[InfoKeys.shortcut.rawValue],
              let shortcut = MASShortcut(from: shortcutString) else {
            if #available(macOS 11.0, *) {
                Logger.app.error("invalid app: \(jsonValue)")
            }
            return nil
        }

        self.appBundleURL = bundleURL
        self.appDisplayName = displayName
        self.shortcut = shortcut
    }

    func encode() -> NSDictionary {
        var dict = [String: Any]()
        dict[InfoKeys.appBundleURL.rawValue] = appBundleURL.absoluteString
        dict[InfoKeys.appDisplayName.rawValue] = appDisplayName
        dict[InfoKeys.shortcut.rawValue] = shortcut ?? NSNull()

        return dict as NSDictionary
    }

    func encodeToJSONValue() -> [String: String] {
        return [
            InfoKeys.appBundleURL.rawValue: appBundleURL.absoluteString,
            InfoKeys.appDisplayName.rawValue: appDisplayName,
            InfoKeys.shortcut.rawValue: shortcut?.toString() ?? ""
        ]
    }

}

func == (lhs: AppModel, rhs: AppModel) -> Bool {
    return lhs.appBundleURL.absoluteString == rhs.appBundleURL.absoluteString
}

extension MASShortcut {

    static let keycodeMap = [
        kVK_ANSI_A: "a",
        kVK_ANSI_S: "s",
        kVK_ANSI_D: "d",
        kVK_ANSI_F: "f",
        kVK_ANSI_H: "h",
        kVK_ANSI_G: "g",
        kVK_ANSI_Z: "z",
        kVK_ANSI_X: "x",
        kVK_ANSI_C: "c",
        kVK_ANSI_V: "v",
        kVK_ANSI_B: "b",
        kVK_ANSI_Q: "q",
        kVK_ANSI_W: "w",
        kVK_ANSI_E: "e",
        kVK_ANSI_R: "r",
        kVK_ANSI_Y: "y",
        kVK_ANSI_T: "t",
        kVK_ANSI_O: "o",
        kVK_ANSI_U: "u",
        kVK_ANSI_I: "i",
        kVK_ANSI_P: "p",
        kVK_ANSI_L: "l",
        kVK_ANSI_J: "j",
        kVK_ANSI_K: "k",
        kVK_ANSI_N: "n",
        kVK_ANSI_M: "m",

        kVK_ANSI_1: "1",
        kVK_ANSI_2: "2",
        kVK_ANSI_3: "3",
        kVK_ANSI_4: "4",
        kVK_ANSI_5: "5",
        kVK_ANSI_6: "6",
        kVK_ANSI_7: "7",
        kVK_ANSI_8: "8",
        kVK_ANSI_9: "9",
        kVK_ANSI_0: "0",

        kVK_ANSI_Equal: "=",
        kVK_ANSI_Minus: "-",
        kVK_ANSI_RightBracket: "]",
        kVK_ANSI_LeftBracket: "[",
        kVK_ANSI_Quote: "\"",
        kVK_ANSI_Semicolon: ";",
        kVK_ANSI_Backslash: "\\",
        kVK_ANSI_Comma: ",",
        kVK_ANSI_Slash: "/",
        kVK_ANSI_Period: ".",
        kVK_ANSI_Grave: "`",

        kVK_ANSI_KeypadDecimal: "numpad_decimal",
        kVK_ANSI_KeypadMultiply: "numpad_multiply",
        kVK_ANSI_KeypadPlus: "numpad_add",
        kVK_ANSI_KeypadDivide: "numpad_divide",
        kVK_ANSI_KeypadMinus: "numpad_subtract",
        kVK_ANSI_KeypadClear: "numpad_clear",
        kVK_ANSI_KeypadEnter: "numpad_enter",
        kVK_ANSI_KeypadEquals: "numpad_equals",
        kVK_ANSI_Keypad0: "numpad0",
        kVK_ANSI_Keypad1: "numpad1",
        kVK_ANSI_Keypad2: "numpad2",
        kVK_ANSI_Keypad3: "numpad3",
        kVK_ANSI_Keypad4: "numpad4",
        kVK_ANSI_Keypad5: "numpad5",
        kVK_ANSI_Keypad6: "numpad6",
        kVK_ANSI_Keypad7: "numpad7",
        kVK_ANSI_Keypad8: "numpad8",
        kVK_ANSI_Keypad9: "numpad9",

        kVK_Return: "return",
        kVK_End: "end",
        kVK_Home: "home",
        kVK_Tab: "tab",
        kVK_Escape: "escape",
        kVK_Space: "space",
        kVK_Delete: "delete",
        kVK_CapsLock: "capslock",
        kVK_PageDown: "pagedown",
        kVK_PageUp: "pageup",

        kVK_LeftArrow: "left",
        kVK_RightArrow: "right",
        kVK_DownArrow: "down",
        kVK_UpArrow: "up",

        kVK_F1: "f1",
        kVK_F2: "f2",
        kVK_F3: "f3",
        kVK_F4: "f4",
        kVK_F5: "f5",
        kVK_F6: "f6",
        kVK_F7: "f7",
        kVK_F8: "f8",
        kVK_F9: "f9",
        kVK_F10: "f10",
        kVK_F11: "f11",
        kVK_F12: "f12",
        kVK_F13: "f13",
        kVK_F14: "f14",
        kVK_F15: "f15",
        kVK_F16: "f16",
        kVK_F17: "f17",
        kVK_F18: "f18",
        kVK_F19: "f19",
        kVK_F20: "f20"
    ]

    static func inversedKeycodeMap() -> [String: Int] {
        var inversedMap = [String: Int]()
        for (key, value) in MASShortcut.keycodeMap {
            inversedMap[value] = key
        }
        return inversedMap
    }

    static let supportedModifiers = [
        NSEvent.ModifierFlags.shift,
        NSEvent.ModifierFlags.control,
        NSEvent.ModifierFlags.option,
        NSEvent.ModifierFlags.command
    ]

    static let modifierMap = [
        NSEvent.ModifierFlags.shift: "shift",
        NSEvent.ModifierFlags.control: "ctrl",
        NSEvent.ModifierFlags.option: "alt",
        NSEvent.ModifierFlags.command: "cmd"
    ]

    static let inversedModifierMap: [String: NSEvent.ModifierFlags] = {
        var inversedMap = [String: NSEvent.ModifierFlags]()
        for (key, value) in MASShortcut.modifierMap {
            inversedMap[value] = key
        }
        return inversedMap
    }()

    convenience init?(from string: String) {
        let components = string.split(separator: "+")
        guard components.count > 0 else { return nil }

        var modifiers = NSEvent.ModifierFlags(rawValue: 0)
        var keyCode = 0
        var hasKeyCode = false
        for key in components {
            if let modifier = MASShortcut.inversedModifierMap[String(key)] {
                guard !modifiers.contains(modifier) else { return nil }
                modifiers.insert(modifier)
            } else if let code = MASShortcut.inversedKeycodeMap()[String(key)] {
                // only support one key code
                // 注意: 不能用 keyCode == 0 判断，因为 kVK_ANSI_A 的值就是 0
                guard !hasKeyCode else { return nil }
                keyCode = code
                hasKeyCode = true
            } else {
                // invalid value
                return nil
            }
        }

        // 纯修饰键（如 "cmd"）不是合法快捷键
        guard hasKeyCode else { return nil }

        self.init(keyCode: keyCode, modifierFlags: modifiers)
    }

    func toString() -> String {
        if #available(macOS 11.0, *) {
            let msg = "keyCode: \(self.keyCode), "
                        + "keyValue: \(MASShortcut.keycodeMap[self.keyCode] ?? ""), "
                        + "modifiers: \(self.modifierFlags.rawValue)"
            Logger.shortcut.info("\(msg)")
        }

        guard let key = MASShortcut.keycodeMap[keyCode] else {
            if #available(macOS 11.0, *) {
                let msg = "unsupported keyCode: \(self.keyCode), modifiers: \(self.modifierFlags.rawValue)"
                Logger.shortcut.warning("\(msg)")
            }
            return ""
        }

        var components = [String]()
        for modifier in MASShortcut.supportedModifiers where modifierFlags.contains(modifier) {
            components.append(MASShortcut.modifierMap[modifier]!)
        }
        components.append(key)
        return components.joined(separator: "+")
    }

}

extension NSEvent.ModifierFlags: Hashable {
    public func hash(into hasher: inout Hasher) {
        hasher.combine(rawValue)
    }
}
