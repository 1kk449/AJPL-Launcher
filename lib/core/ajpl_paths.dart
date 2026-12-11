import 'dart:io';

class AjplPaths {
  AjplPaths._();

  static String get _appDataPath {
    final v = Platform.environment['APPDATA'];
    if (v != null && v.isNotEmpty) return v;
    // Android / 其他平台没有 APPDATA，用应用私有临时目录兜底
    return Directory.systemTemp.path;
  }

  static String get _sep => Platform.isWindows ? '\\' : '/';

  static final Directory rootDir = Directory('$_appDataPath${_sep}AJPL');
  static final Directory logDir = Directory('${rootDir.path}${_sep}Logs');

  static void ensureLogDir() {
    if (!logDir.existsSync()) {
      logDir.createSync(recursive: true);
    }
  }

  static File makeSessionLogFile() {
    ensureLogDir();
    final now = DateTime.now();
    final stamp =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_'
        '${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}${now.second.toString().padLeft(2, '0')}';
    return File('${logDir.path}${_sep}ajpl_session_$stamp.log');
  }
}
