import 'package:flutter/material.dart';

import '../screenshots/scenes/ocr_scenes.dart';

/// "Fill from a document" with a fake scanner, for the phone without an OCR
/// service: any source "reads" an invented sample, nothing leaves the phone,
/// and a second scan shows the remembered mapping.
class DebugOcrView extends StatelessWidget {
  const DebugOcrView({super.key});

  @override
  Widget build(BuildContext context) => const Scaffold(body: OcrEntryScene());
}
