import 'dart:convert';
import 'dart:io';

/// The cases `proofs/Vectors.lean` computed from a Lean model, by name.
Map<String, Object?> leanVectors(String name) =>
    jsonDecode(File('../proofs/vectors/$name.json').readAsStringSync())
        as Map<String, Object?>;
