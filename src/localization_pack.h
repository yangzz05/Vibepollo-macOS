#pragma once

// 与 system_tray.cpp 的 tray_pick 同源的轻量出口钩子：
// 从 Contents/Resources/local/zh.json 的 controlStrings 表按英文原文查中文译文，
// 缺失键或 locale 非 zh 时原样回退英文。所有上游源码与内部标识保持英文，
// 只在 HTTP 下发出口映射，避免触碰 reserved_name / 排序 / 缓存 / 日志。
#include <string>
#include <string_view>
#include <unordered_map>

#if defined(__APPLE__) || defined(__MACH__)
  #include <CoreFoundation/CoreFoundation.h>
  #include <fstream>
  #include <limits.h>
  #include <nlohmann/json.hpp>

  #include "config.h"
#endif

namespace control_i18n {
  inline std::string localized(std::string_view en) {
#if defined(__APPLE__) || defined(__MACH__)
    {
      auto read_gate = config::acquire_apply_read_gate();
      const auto &loc = config::sunshine.locale;
      if (!(loc.size() >= 2 &&
            (loc[0] == 'z' || loc[0] == 'Z') &&
            (loc[1] == 'h' || loc[1] == 'H'))) {
        return std::string {en};
      }
    }

    static const std::unordered_map<std::string, std::string> table = [] {
      std::unordered_map<std::string, std::string> result;
      if (auto bundle_url = CFBundleCopyResourcesDirectoryURL(CFBundleGetMainBundle())) {
        char res_path[PATH_MAX] = {0};
        auto ok = CFURLGetFileSystemRepresentation(
          bundle_url, true, reinterpret_cast<UInt8 *>(res_path), sizeof(res_path));
        CFRelease(bundle_url);
        if (ok) {
          std::ifstream in(std::string(res_path) + "/local/zh.json");
          if (in.good()) {
            try {
              auto doc = nlohmann::json::parse(in);
              if (doc.contains("controlStrings")) {
                for (auto &[key, value] : doc["controlStrings"].items()) {
                  if (value.is_string()) result.emplace(key, value.get<std::string>());
                }
              }
            } catch (const std::exception &) {
              // 语言包损坏时回退英文，不影响服务运行。
            }
          }
        }
      }
      return result;
    }();

    // 控制条目可能带前导空格做排序（ranked_title），保留空白前缀只翻译可见部分。
    const auto first_visible = en.find_first_not_of(" \t\r\n");
    if (first_visible == std::string_view::npos) return std::string {en};
    auto it = table.find(std::string {en.substr(first_visible)});
    if (it == table.end()) return std::string {en};
    std::string out;
    out.reserve(first_visible + it->second.size());
    out.append(en.substr(0, first_visible));
    out.append(it->second);
    return out;
#else
    return std::string {en};
#endif
  }
}  // namespace control_i18n
