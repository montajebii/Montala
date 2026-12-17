import 'dart:io';

import 'package:montala/cli/cli.dart';

Future<void> main(List<String> args) async {
  exitCode = await MontalaCli().run(args);
}
