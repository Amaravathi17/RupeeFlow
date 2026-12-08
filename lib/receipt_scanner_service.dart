import 'package:flutter/foundation.dart' show kIsWeb, debugPrint;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

class ScannedReceipt {
  final String? merchant;
  final double? totalAmount;
  final String? category;

  ScannedReceipt({
    this.merchant,
    this.totalAmount,
    this.category,
  });
}

class ReceiptScannerService {
  static final ImagePicker _picker = ImagePicker();

  static Future<ScannedReceipt?> scanReceipt(ImageSource source) async {
    if (kIsWeb) {
      debugPrint('Receipt OCR is only supported on Android/iOS.');
      return null;
    }

    final XFile? image = await _picker.pickImage(
      source: source,
      imageQuality: 85,
    );
    if (image == null) return null;

    final inputImage = InputImage.fromFilePath(image.path);
    final textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);

    try {
      final RecognizedText recognizedText =
          await textRecognizer.processImage(inputImage);
      final lines = recognizedText.blocks
          .expand((block) => block.lines)
          .map((line) => line.text.trim())
          .where((text) => text.isNotEmpty)
          .toList();

      if (lines.isEmpty) return null;

      return ScannedReceipt(
        merchant: _extractMerchant(lines),
        totalAmount: _extractTotalAmount(lines),
        category: _inferCategory(recognizedText.text),
      );
    } catch (e) {
      debugPrint('Receipt scan error: $e');
      return null;
    } finally {
      await textRecognizer.close();
    }
  }

  static String? _extractMerchant(List<String> lines) {
    for (final line in lines.take(4)) {
      final cleaned = line.replaceAll(RegExp(r'[^a-zA-Z0-9\s&.-]'), '').trim();
      if (cleaned.length >= 3 && !RegExp(r'^\d+$').hasMatch(cleaned)) {
        return cleaned;
      }
    }
    return null;
  }

  static double? _extractTotalAmount(List<String> lines) {
    final totalKeywords = RegExp(
      r'(grand\s*total|net\s*amount|total\s*payable|amount\s*due|total)',
      caseSensitive: false,
    );
    final amountPattern = RegExp(
      r'(?:₹|Rs\.?|INR)?\s*(\d{1,3}(?:,\d{3})*(?:\.\d{1,2})|\d+(?:\.\d{1,2}))',
    );

    for (int i = 0; i < lines.length; i++) {
      if (totalKeywords.hasMatch(lines[i])) {
        final match = amountPattern.firstMatch(lines[i]);
        if (match != null) {
          return double.tryParse(match.group(1)!.replaceAll(',', ''));
        }
        if (i + 1 < lines.length) {
          final nextLineMatch = amountPattern.firstMatch(lines[i + 1]);
          if (nextLineMatch != null) {
            return double.tryParse(nextLineMatch.group(1)!.replaceAll(',', ''));
          }
        }
      }
    }

    double? maxVal;
    for (final line in lines) {
      for (final match in amountPattern.allMatches(line)) {
        final raw = match.group(1)!.replaceAll(',', '');
        if (!raw.contains('.')) continue;
        final val = double.tryParse(raw);
        if (val != null && (maxVal == null || val > maxVal)) {
          maxVal = val;
        }
      }
    }
    return maxVal;
  }

  static String _inferCategory(String fullText) {
    final lower = fullText.toLowerCase();
    if (RegExp(r'(swiggy|zomato|restaurant|cafe|bakery|pizza|biryani|tea|coffee|hotel|mess|food)').hasMatch(lower)) {
      return 'Food';
    }
    if (RegExp(r'(petrol|fuel|uber|ola|rapido|metro|bus|irctc|train|flight|parking|toll)').hasMatch(lower)) {
      return 'Travel';
    }
    if (RegExp(r'(mart|supermarket|grocery|kirana|mall|amazon|flipkart|store|fashion|trends|reliance)').hasMatch(lower)) {
      return 'Shopping';
    }
    if (RegExp(r'(electricity|recharge|broadband|wifi|jio|airtel|vi|bsnl|bill|gas|water|rent|dth)').hasMatch(lower)) {
      return 'Bills';
    }
    return 'Other';
  }
}