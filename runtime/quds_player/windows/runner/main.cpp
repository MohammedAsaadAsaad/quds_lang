#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <shobjidl.h>
#include <windows.h>

#include <cctype>
#include <string>
#include <vector>

#include "flutter_window.h"
#include "utils.h"

namespace {

std::wstring Utf8ToWide(const std::string& utf8) {
  if (utf8.empty()) return std::wstring();
  int needed = ::MultiByteToWideChar(CP_UTF8, 0, utf8.data(),
                                     static_cast<int>(utf8.size()), nullptr, 0);
  if (needed <= 0) return std::wstring();
  std::wstring out(needed, L'\0');
  ::MultiByteToWideChar(CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()),
                        out.data(), needed);
  return out;
}

std::string FindCliFlag(const std::vector<std::string>& args,
                        const std::string& flag) {
  const std::string prefix = flag + "=";
  for (size_t i = 0; i < args.size(); ++i) {
    if (args[i] == flag && i + 1 < args.size()) {
      return args[i + 1];
    }
    if (args[i].rfind(prefix, 0) == 0) {
      return args[i].substr(prefix.size());
    }
  }
  return std::string();
}

std::wstring BuildStandaloneAumid(const std::string& raw_id) {
  std::string out;
  for (unsigned char ch : raw_id) {
    if (std::isalnum(ch)) {
      out.push_back(static_cast<char>(std::tolower(ch)));
    } else {
      out.push_back('_');
    }
  }
  while (!out.empty() && out.front() == '_') out.erase(out.begin());
  while (!out.empty() && out.back() == '_') out.pop_back();
  if (out.empty()) out = "app";
  if (out.size() > 60) {
    out.resize(60);
    while (!out.empty() && out.back() == '_') out.pop_back();
  }
  if (out.empty() || !std::isalpha(static_cast<unsigned char>(out.front()))) {
    out = "q_" + out;
  }
  return Utf8ToWide("dev.quds.qapp." + out);
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  std::vector<std::string> command_line_arguments = GetCommandLineArguments();
  std::string app_id = FindCliFlag(command_line_arguments, "--app-id");
  std::string title_utf8 = FindCliFlag(command_line_arguments, "--title");
  std::string icon_utf8 = FindCliFlag(command_line_arguments, "--icon");

  // Assign an explicit per-app AppUserModelID BEFORE creating the window so
  // Windows Taskbar treats each standalone .qapp as an independent native app.
  if (!app_id.empty()) {
    std::wstring aumid = BuildStandaloneAumid(app_id);
    ::SetCurrentProcessExplicitAppUserModelID(aumid.c_str());
  }

  flutter::DartProject project(L"data");
  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  std::wstring window_title =
      title_utf8.empty() ? L"Quds Player" : Utf8ToWide(title_utf8);
  if (!window.Create(window_title, origin, size)) {
    return EXIT_FAILURE;
  }

  // Apply the .qapp's custom .ico icon to both title bar and Taskbar button.
  if (!icon_utf8.empty()) {
    HWND hwnd = window.GetHandle();
    std::wstring wide_icon = Utf8ToWide(icon_utf8);
    if (hwnd != nullptr && !wide_icon.empty()) {
      HICON big_icon = static_cast<HICON>(::LoadImageW(
          nullptr, wide_icon.c_str(), IMAGE_ICON, 0, 0,
          LR_LOADFROMFILE | LR_DEFAULTSIZE));
      HICON small_icon = static_cast<HICON>(::LoadImageW(
          nullptr, wide_icon.c_str(), IMAGE_ICON, 16, 16, LR_LOADFROMFILE));
      if (big_icon != nullptr) {
        ::SendMessageW(hwnd, WM_SETICON, ICON_BIG,
                       reinterpret_cast<LPARAM>(big_icon));
      }
      if (small_icon != nullptr) {
        ::SendMessageW(hwnd, WM_SETICON, ICON_SMALL,
                       reinterpret_cast<LPARAM>(small_icon));
      } else if (big_icon != nullptr) {
        ::SendMessageW(hwnd, WM_SETICON, ICON_SMALL,
                       reinterpret_cast<LPARAM>(big_icon));
      }
    }
  }

  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
