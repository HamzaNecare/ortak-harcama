import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:receipt_parser/receipt_parser.dart';

import '../balances/balances.dart';
import 'receipt_ocr.dart';

/// "Fişten ekle": fişi kameradan, galeriden ya da metin olarak alır, ayrıştırır ve
/// ürün bazında doldurulmuş harcama taslağını açar. Kaydedilirse para görünümleri tazelenir.
Future<void> startReceiptImport(BuildContext context, WidgetRef ref, String groupId) async {
  final ocr = ref.read(receiptOcrProvider);
  final source = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            enabled: ocr != null,
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Kamerayla tara'),
            subtitle: Text(
              ocr != null
                  ? 'Fişi düz bir zemine koy, tamamı kadraja girsin'
                  : 'Yalnızca Android/iOS uygulamasında',
            ),
            onTap: () => Navigator.pop(ctx, 'camera'),
          ),
          ListTile(
            enabled: ocr != null,
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Galeriden seç'),
            onTap: () => Navigator.pop(ctx, 'gallery'),
          ),
          ListTile(
            leading: const Icon(Icons.content_paste),
            title: const Text('Fiş metnini yapıştır'),
            subtitle: const Text('Başka bir OCR aracının çıktısı ya da elle yazılmış fiş'),
            onTap: () => Navigator.pop(ctx, 'paste'),
          ),
        ],
      ),
    ),
  );
  if (source == null || !context.mounted) return;

  final ParsedReceipt? receipt;
  if (source == 'paste') {
    receipt = await showDialog<ParsedReceipt>(
      context: context,
      builder: (_) => const _PasteReceiptDialog(),
    );
  } else {
    receipt = await _scan(
      context,
      ref,
      ocr!,
      source == 'camera' ? ImageSource.camera : ImageSource.gallery,
    );
  }
  if (receipt == null || !context.mounted) return;

  final added = await context.push<bool>('/groups/$groupId/expenses/new', extra: receipt);
  if (added == true) refreshGroupMoney(ref, groupId);
}

Future<ParsedReceipt?> _scan(
  BuildContext context,
  WidgetRef ref,
  ReceiptOcr ocr,
  ImageSource source,
) async {
  final path = await ref.read(pickReceiptImageProvider)(source);
  if (path == null || !context.mounted) return null;

  // İşlem sürerken kapatılamayan bekleme diyaloğu
  final navigator = Navigator.of(context, rootNavigator: true);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            CircularProgressIndicator(),
            SizedBox(width: 20),
            Expanded(child: Text('Fiş okunuyor…')),
          ],
        ),
      ),
    ),
  );

  OcrResult? result;
  Object? error;
  try {
    result = await ocr.recognize(path);
  } catch (e) {
    error = e;
  } finally {
    navigator.pop();
  }
  if (!context.mounted) return null;

  if (result == null) {
    debugPrint('OCR hatası: $error');
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Fiş okunamadı. Lütfen tekrar dene.')),
    );
    return null;
  }

  final receipt = const ReceiptParser().parseOcr(result.lines);
  debugPrint(
    'OCR: ${result.lines.length} satır, ${result.elapsedMs} ms, '
    '${receipt.items.length} kalem, toplam ${receipt.totalKurus}',
  );
  if (receipt.items.isEmpty) {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Fişte kalem bulunamadı'),
        content: const Text(
          'Fişi daha iyi ışıkta, düz ve kadrajı dolduracak şekilde tekrar çek. '
          'İstersen harcamayı elle de girebilirsin.',
        ),
        actions: [
          FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Tamam')),
        ],
      ),
    );
    return null;
  }
  return receipt;
}

class _PasteReceiptDialog extends StatefulWidget {
  const _PasteReceiptDialog();

  @override
  State<_PasteReceiptDialog> createState() => _PasteReceiptDialogState();
}

class _PasteReceiptDialogState extends State<_PasteReceiptDialog> {
  final _text = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _parse() {
    final receipt = const ReceiptParser().parseText(_text.text);
    if (receipt.items.isEmpty) {
      setState(() => _error = 'Fişte kalem bulunamadı. Her satırda "ÜRÜN   12,50" biçimi olmalı.');
      return;
    }
    Navigator.pop(context, receipt);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Fiş metni'),
      content: SizedBox(
        width: 480,
        child: TextField(
          controller: _text,
          autofocus: true,
          minLines: 8,
          maxLines: 16,
          // 16'dan küçük yazıda iPhone Safari alana dokununca sayfayı yakınlaştırır ve geri
          // dönmez (web); bu alan da diğerleri gibi 16 punto kalmalı.
          style: const TextStyle(fontFamily: 'monospace', fontSize: 16),
          decoration: InputDecoration(
            hintText: 'ÖRNEK MARKET\nSÜT 1 L      *34,50\nEKMEK        *25,00\nTOPLAM       *59,50',
            errorText: _error,
            errorMaxLines: 3,
            border: const OutlineInputBorder(),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
        FilledButton(onPressed: _parse, child: const Text('Ayrıştır')),
      ],
    );
  }
}
