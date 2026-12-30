import 'dart:io';
import 'dart:ui';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';

import '../logic/language.dart';
import '../logic/photo_text.dart';

/// Takes photos and reads them, so tests can stand in for the phone.
abstract interface class PhotoEngine {
  /// The path of a new photo, or of a picture from the phone. Null when the
  /// user backs out.
  Future<String?> pick({required bool camera});

  /// A photo that was taken while the phone had closed the app to free up
  /// memory.
  Future<String?> lost();

  Future<PhotoText> read(String path, Size size, Script script);
}

/// Decodes a photo and turns it upright.
Future<Image> loadPhoto(String path) async {
  final codec = await instantiateImageCodec(await File(path).readAsBytes());
  final frame = await codec.getNextFrame();
  codec.dispose();
  return frame.image;
}

/// The phone's own camera and gallery, and Google's reader. All of it works
/// offline.
class PhoneEngine implements PhotoEngine {
  @override
  Future<String?> pick({required bool camera}) async {
    if (ImagePickerPlatform.instance case final ImagePickerAndroid android) {
      android.useAndroidPhotoPicker = true;
    }
    // Large enough for small print, small enough to be quick.
    final photo = await ImagePicker().pickImage(
      source: camera ? ImageSource.camera : ImageSource.gallery,
      maxWidth: 2600,
      maxHeight: 2600,
      imageQuality: 92,
      requestFullMetadata: false,
    );
    return photo?.path;
  }

  @override
  Future<String?> lost() async {
    if (!Platform.isAndroid) return null;
    return (await ImagePicker().retrieveLostData()).file?.path;
  }

  @override
  Future<PhotoText> read(String path, Size size, Script script) async {
    final reader = TextRecognizer(
      script: switch (script) {
        Script.latin => TextRecognitionScript.latin,
        Script.chinese => TextRecognitionScript.chinese,
        Script.japanese => TextRecognitionScript.japanese,
        Script.korean => TextRecognitionScript.korean,
      },
    );
    try {
      final text = await reader.processImage(InputImage.fromFilePath(path));
      return PhotoText(size, [
        for (final b in text.blocks)
          [
            for (final l in b.lines)
              if (l.text.trim().isNotEmpty) _line(l),
          ],
      ]);
    } finally {
      await reader.close();
    }
  }

  static PhotoLine _line(TextLine l) {
    final box = l.boundingBox;
    final corners = l.cornerPoints.length == 4
        ? [for (final p in l.cornerPoints) Offset(p.x + .0, p.y + .0)]
        : [box.topLeft, box.topRight, box.bottomRight, box.bottomLeft];
    final language = l.recognizedLanguages.firstOrNull;
    return PhotoLine(
      l.text.trim(),
      corners,
      language: language == null || language == 'und' ? null : language,
    );
  }
}

/// Reads a photo that could be in any language, and says which one it is, or
/// null when it can't be told. Tries the [likely] kind of writing first. On a
/// sign in two languages, [from] is the one to go for.
Future<(PhotoText, Language?)> readAnyLanguage(
  PhotoEngine photos,
  String path,
  Size size, {
  required Script likely,
  required Script from,
}) async {
  final first = await photos.read(path, size, likely);
  var best = first, language = photoLanguage(first, expected: from);
  if (language?.script == Script.latin) return (first, language);
  // The Asian readers each see something in the others' writing, so the one
  // that makes sense of the most wins.
  var most = language?.script == likely ? lettersIn(first, likely) : 0;
  for (final script in Script.values.skip(1)) {
    if (script == likely) continue;
    final text = await photos.read(path, size, script);
    final found = photoLanguage(text), letters = lettersIn(text, script);
    if (found?.script == script && letters > most) {
      (best, language, most) = (text, found, letters);
    }
  }
  return (best, language);
}

/// For receipts, which can be in any language. Every reader knows Latin, so
/// the others are only needed when there's little but numbers.
Future<PhotoText> readAnyScript(
  PhotoEngine photos,
  String path,
  Size size,
) async {
  final latin = await photos.read(path, size, Script.latin);
  if (!mostlyNumbers(latin)) return latin;
  var best = latin, most = lettersIn(latin, Script.latin);
  for (final script in Script.values.skip(1)) {
    final text = await photos.read(path, size, script);
    final letters = lettersIn(text, script);
    if (letters > most) (best, most) = (text, letters);
  }
  return best;
}
