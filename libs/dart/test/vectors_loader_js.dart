import 'dart:convert';

// Generated, untracked: run `dart run tool/gen_vectors.dart` first.
import 'vectors_data.g.dart';

Map<String, dynamic> loadVectors() =>
    jsonDecode(vectorsJson) as Map<String, dynamic>;

const String platformName = 'js';
