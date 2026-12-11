import 'dart:ffi';

import 'package:ffi/ffi.dart';

typedef _FindWindowWNative = Pointer<Void> Function(
    Pointer<Utf16> lpClassName, Pointer<Utf16> lpWindowName);
typedef _FindWindowWDart = Pointer<Void> Function(
    Pointer<Utf16> lpClassName, Pointer<Utf16> lpWindowName);

typedef _SetWindowPosNative = Int32 Function(Pointer<Void> hWnd,
    IntPtr hWndInsertAfter, Int32 x, Int32 y, Int32 cx, Int32 cy, Uint32 uFlags);
typedef _SetWindowPosDart = int Function(
    Pointer<Void> hWnd, int after, int x, int y, int cx, int cy, int flags);

typedef _ShowWindowNative = Int32 Function(Pointer<Void> hWnd, Int32 nCmdShow);
typedef _ShowWindowDart = int Function(Pointer<Void> hWnd, int cmd);

typedef _GetWindowLongNative = Int64 Function(Pointer<Void> hWnd, Int32 nIndex);
typedef _GetWindowLongDart = int Function(Pointer<Void> hWnd, int index);

typedef _IsWindowVisibleNative = Int32 Function(Pointer<Void> hWnd);
typedef _IsWindowVisibleDart = int Function(Pointer<Void> hWnd);

typedef _GetActiveWindowNative = Pointer<Void> Function();
typedef _GetActiveWindowDart = Pointer<Void> Function();

/// 窗口相关的原生能力：窗口置顶 / 最小化。
///
/// 直接用 user32 操作 Flutter 主窗口（窗口类名固定为
/// FLUTTER_RUNNER_WIN32_WINDOW），不依赖额外插件。
class WindowService {
  WindowService._();

  static final DynamicLibrary _user32 = DynamicLibrary.open('user32.dll');

  static final _FindWindowWDart _findWindowW = _user32.lookupFunction<
      _FindWindowWNative, _FindWindowWDart>('FindWindowW');
  static final _SetWindowPosDart _setWindowPos = _user32.lookupFunction<
      _SetWindowPosNative, _SetWindowPosDart>('SetWindowPos');
  static final _ShowWindowDart _showWindow = _user32.lookupFunction<
      _ShowWindowNative, _ShowWindowDart>('ShowWindow');
  static final _GetWindowLongDart _getWindowLong = _user32.lookupFunction<
      _GetWindowLongNative, _GetWindowLongDart>('GetWindowLongPtrW');
  static final _IsWindowVisibleDart _isWindowVisible = _user32.lookupFunction<
      _IsWindowVisibleNative, _IsWindowVisibleDart>('IsWindowVisible');
  static final _GetActiveWindowDart _getActiveWindow =
      _user32.lookupFunction<_GetActiveWindowNative, _GetActiveWindowDart>(
          'GetActiveWindow');

  static Pointer<Void>? _cached;

  /// 找到启动器主窗口
  static Pointer<Void> _mainWindow() {
    final cached = _cached;
    if (cached != null && cached != nullptr && _isWindowVisible(cached) != 0) {
      return cached;
    }
    final cls = 'FLUTTER_RUNNER_WIN32_WINDOW'.toNativeUtf16();
    Pointer<Void> hwnd = nullptr;
    try {
      hwnd = _findWindowW(cls, nullptr);
    } finally {
      calloc.free(cls);
    }
    if (hwnd == nullptr) hwnd = _getActiveWindow();
    _cached = hwnd;
    return hwnd;
  }

  /// 设置窗口是否置顶
  static bool setTopmost(bool on) {
    final hwnd = _mainWindow();
    if (hwnd == nullptr) return false;
    // HWND_TOPMOST = -1, HWND_NOTOPMOST = -2
    const swpNoSize = 0x0001;
    const swpNoMove = 0x0002;
    const swpNoActivate = 0x0010;
    final r = _setWindowPos(
        hwnd, on ? -1 : -2, 0, 0, 0, 0, swpNoSize | swpNoMove | swpNoActivate);
    return r != 0;
  }

  /// 最小化启动器窗口
  static bool minimize() {
    final hwnd = _mainWindow();
    if (hwnd == nullptr) return false;
    const swMinimize = 6;
    return _showWindow(hwnd, swMinimize) != 0;
  }

  /// 窗口当前是否置顶（用于启动时同步 UI）
  static bool isTopmost() {
    final hwnd = _mainWindow();
    if (hwnd == nullptr) return false;
    const gwlExStyle = -20;
    const wsExTopmost = 0x00000008;
    return (_getWindowLong(hwnd, gwlExStyle) & wsExTopmost) != 0;
  }
}
