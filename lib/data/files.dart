import 'dart:convert';

import 'package:file_picker/file_picker.dart';

/// Saves and opens files, so tests can stand in for the phone.
abstract interface class FileEngine {
  /// Lets the user pick a place for the file. False when they back out.
  Future<bool> save(String name, String text);

  /// The text of a file the user picks, or null when they back out.
  Future<String?> open();
}

/// The phone's own file screens, which include cloud drives.
class PhoneFiles implements FileEngine {
  const PhoneFiles();

  @override
  Future<bool> save(String name, String text) async =>
      await FilePicker.saveFile(
        fileName: name,
        bytes: utf8.encode(text),
        mimeType: 'application/json',
      ) !=
      null;

  @override
  Future<String?> open() async {
    // Any type: cloud drives and chats often lose what kind of file it is.
    final file = await FilePicker.pickFile();
    if (file == null) return null;
    try {
      if ((await file.length() ?? 0) > _largest) return '';
      return utf8.decode(await file.readAsBytes(), allowMalformed: true);
    } finally {
      // The phone hands over a copy. Don't leave it lying around.
      await FilePicker.clearTemporaryFiles();
    }
  }

  /// Far more than a lifetime of bills. Saves reading a video by mistake.
  static const _largest = 32 << 20;
}
