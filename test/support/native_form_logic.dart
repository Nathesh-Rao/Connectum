import 'dart:convert';
import 'dart:io';

/// The form logic's engine in `flutter test`: the package looks for its
/// library under `native/build/` of the working directory, so a temporary
/// directory holding a link to the library the package ships for macOS is made
/// the working directory. Returns why it can't be used, or null.
String? useNativeFormLogic() {
  if (!Platform.isMacOS) return 'the package ships a test library for macOS';
  final root = Directory.current.path;
  final config = File('$root/.dart_tool/package_config.json');
  final packages = (jsonDecode(config.readAsStringSync()) as Map)['packages'];
  final found = (packages as List).cast<Map>().firstWhere(
    (p) => p['name'] == 'quickjs_engine',
  );
  final folder = config.uri.resolve('${found['rootUri']}/').toFilePath();
  const name = 'libquickjs_c_bridge_plugin.dylib';
  final library = '${folder}macos/Frameworks/$name';
  if (!File(library).existsSync()) return 'no $name in the package';
  final temp = Directory.systemTemp.createTempSync('form_logic');
  Directory('${temp.path}/native/build').createSync(recursive: true);
  Link('${temp.path}/native/build/$name').createSync(library);
  Directory.current = temp;
  return null;
}

/// Back to the project folder; the temporary one goes.
void leaveNativeFormLogic(String root) {
  final temp = Directory.current;
  Directory.current = root;
  if (temp.path != root && temp.path.contains('form_logic')) {
    temp.deleteSync(recursive: true);
  }
}
