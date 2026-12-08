import 'dart:convert';
import 'dart:typed_data';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ProfileImageService {
  static const String _storageKey = 'rupeeflow_profile_image_b64';
  static final ImagePicker _picker = ImagePicker();

  static Future<Uint8List?> pickAndSaveProfileImage({
    ImageSource source = ImageSource.gallery,
  }) async {
    final XFile? pickedFile = await _picker.pickImage(
      source: source,
      maxWidth: 512,
      maxHeight: 512,
      imageQuality: 80,
    );

    if (pickedFile == null) return null;

    final Uint8List bytes = await pickedFile.readAsBytes();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_storageKey, base64Encode(bytes));
    return bytes;
  }

  static Future<Uint8List?> loadProfileImage() async {
    final prefs = await SharedPreferences.getInstance();
    final String? encoded = prefs.getString(_storageKey);
    if (encoded == null || encoded.isEmpty) return null;
    return base64Decode(encoded);
  }

  static Future<void> clearProfileImage() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_storageKey);
  }
}