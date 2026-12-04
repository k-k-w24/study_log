import 'dart:io';

import 'package:path/path.dart' as p;

/// 教材・活動の画像をアプリ内のフォルダに保存する。
///
/// DB にはファイル名だけを保存し、表示時にフォルダと結合する
/// （iOS ではアプリのフォルダの絶対パスが更新で変わるため）。
class ResourceImageStore {
  ResourceImageStore(this.directory);

  final Directory directory;

  File fileFor(String name) => File(p.join(directory.path, name));

  /// [sourcePath] の画像をコピーして保存し、保存したファイル名を返す。
  Future<String> save(String sourcePath) async {
    await directory.create(recursive: true);
    final ext = p.extension(sourcePath).toLowerCase();
    final name =
        'res_${DateTime.now().microsecondsSinceEpoch}${ext.isEmpty ? '.jpg' : ext}';
    await File(sourcePath).copy(fileFor(name).path);
    return name;
  }

  Future<void> delete(String name) async {
    final f = fileFor(name);
    if (await f.exists()) await f.delete();
  }
}
