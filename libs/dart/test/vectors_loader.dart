// Loads the shared vectors. On the VM the file is read from the repository; compiled to
// JavaScript (dart test -p node) there is no dart:io, so the same file is embedded by
// tool/gen_vectors.dart into an untracked source file at test time.
export 'vectors_loader_js.dart' if (dart.library.io) 'vectors_loader_io.dart';
