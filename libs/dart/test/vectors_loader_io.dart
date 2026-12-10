import 'dart:convert';
import 'dart:io';

/// The shared test suite, read from the repository (never copied).
Map<String, dynamic> loadVectors() =>
    jsonDecode(File('../../vectors/vectors.json').readAsStringSync())
        as Map<String, dynamic>;

const String platformName = 'vm';
