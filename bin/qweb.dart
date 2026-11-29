import 'quds.dart' as quds_cli;

/// Shortcut CLI entrypoint for `quds web` commands (`qweb serve`, `qweb ps`,
/// `qweb stop`, `qweb logs`, `qweb bump-cache`, `qweb panel`, `qweb add`,
/// `qweb remove`, `qweb craft`).
Future<void> main(List<String> arguments) async {
  if (arguments.length == 1 &&
      (arguments.first == '--version' ||
          arguments.first == '-v' ||
          arguments.first == 'version')) {
    await quds_cli.main(['--version']);
    return;
  }
  await quds_cli.main(['web', ...arguments]);
}
