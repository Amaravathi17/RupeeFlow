import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

class ScannedReceipt {
  final String? merchant;
  final double? totalAmount;

  ScannedReceipt({this.merchant, this.totalAmount});
}

class ReceiptScannerService {
  static final ImagePicker _picker = ImagePicker();

  static Future<ScannedReceipt?> scanReceipt(ImageSource source) async {
    final XFile? imageFile = await _picker.pickImage(
      source: source,
      imageQuality: 85,
    );
    if (imageFile == null) return null;

    final inputImage = InputImage.fromFile(File(imageFile.path));
    final textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);

    try {
      final RecognizedText recognizedText =
          await textRecognizer.processImage(inputImage);
      debugPrint('OCR RAW TEXT:\n${recognizedText.text}');
      return _parseReceiptData(recognizedText.text);
    } catch (e) {
      debugPrint('OCR ERROR: $e');
      return null;
    } finally {
      await textRecognizer.close();
    }
  }

  static ScannedReceipt _parseReceiptData(String rawText) {
    final lines = rawText
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    if (lines.isEmpty) {
      return ScannedReceipt(merchant: null, totalAmount: null);
    }

    // Pick first meaningful line (skip pure numbers/symbols) as merchant name
    String? detectedMerchant = lines.firstWhere(
      (l) => RegExp(r'[a-zA-Z]{2,}').hasMatch(l),
      orElse: () => lines.first,
    );

    final totalKeywordRegex = RegExp(
      r'(?:grand\s*total|net\s*total|total\s*amount|amount\s*due|net\s*payable|total|balance\s*due)',
      caseSensitive: false,
    );

    final amountRegex = RegExp(
      r'(?:rs\.?|inr|₹)?\s*([0-9]{1,3}(?:,[0-9]{3})*(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)',
      caseSensitive: false,
    );

    double? extractedAmount;

    // Pass 1: Look for explicit Total keywords (same line or immediate next line)
    for (int i = 0; i < lines.length; i++) {
      if (totalKeywordRegex.hasMatch(lines[i])) {
        // Check same line after the keyword
        final afterKeyword = lines[i].replaceFirst(totalKeywordRegex, '');
        final sameLineMatch = amountRegex.firstMatch(afterKeyword);
        if (sameLineMatch != null && sameLineMatch.group(1) != null) {
          final val = double.tryParse(sameLineMatch.group(1)!.replaceAll(',', ''));
          if (val != null && val > 0) {
            extractedAmount = val;
            break;
          }
        }
        // Check immediate next line if amount wrapped onto next line
        if (i + 1 < lines.length) {
          final nextLineMatch = amountRegex.firstMatch(lines[i + 1]);
          if (nextLineMatch != null && nextLineMatch.group(1) != null) {
            final val = double.tryParse(nextLineMatch.group(1)!.replaceAll(',', ''));
            if (val != null && val > 0) {
              extractedAmount = val;
              break;
            }
          }
        }
      }
    }

    // Pass 2: Fallback to largest decimal amount in the receipt
    if (extractedAmount == null) {
      final decimalRegex = RegExp(r'\b([0-9]{1,3}(?:,[0-9]{3})*\.[0-9]{2}|[0-9]+\.[0-9]{2})\b');
      final List<double> foundAmounts = [];
      for (final line in lines) {
        for (final m in decimalRegex.allMatches(line)) {
          final val = double.tryParse((m.group(1) ?? '').replaceAll(',', ''));
          if (val != null && val > 0) foundAmounts.add(val);
        }
      }
      if (foundAmounts.isNotEmpty) {
        foundAmounts.sort();
        extractedAmount = foundAmounts.last;
      }
    }

    return ScannedReceipt(
      merchant: detectedMerchant,
      totalAmount: extractedAmount,
    );
  }
}