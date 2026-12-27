import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:receipt_parser/receipt_parser.dart';

import '../../core/api_client.dart';
import '../balances/balances.dart';
import 'receipt_ai.dart';
import 'receipt_ocr.dart';

/// "Fişten ekle": fişi kameradan, galeriden ya da metin olarak alır, okur ve ürün bazında
/// doldurulmuş harcama taslağını açar. Kaydedilirse para görünümleri tazelenir.
///
/// Okuma sırası: önce cihazdaki ML Kit + ayrıştırıcı. Kalemler fiş toplamını tutmuyorsa
/// (ya da cihazda OCR yoksa — web) ve sunucuda açıksa, kullanıcının onayıyla yapay zekâ.
Future<void> startReceiptImport(BuildContext context, WidgetRef ref, String groupId) async {
  final receipt = await importReceipt(context, ref);
  if (receipt == null || !context.mounted) return;

  final added = await context.push<bool>('/groups/$groupId/expenses/new', extra: receipt);
  if (added == true) refreshGroupMoney(ref, groupId);
}

/// Fişin nereden alınacağını sorar ve okur; vazgeçilirse ya da okunamazsa `null`.
Future<ParsedReceipt?> importReceipt(BuildContext context, WidgetRef ref) async {
  final ocr = ref.read(receiptOcrProvider);
  ref.invalidate(aiReceiptProvider); // sunucu ayarı değişmiş olabilir
  final source = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (_) => _SourceSheet(hasOcr: ocr != null),
  );
  if (source == null || !context.mounted) return null;

  if (source == 'paste') {
    return showDialog<ParsedReceipt>(
      context: context,
      builder: (_) => const _PasteReceiptDialog(),
    );
  }
  return _scan(
    context,
    ref,
    ocr,
    source == 'camera' ? ImageSource.camera : ImageSource.gallery,
  );
}

class _SourceSheet extends ConsumerWidget {
  const _SourceSheet({required this.hasOcr});

  final bool hasOcr;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ai = ref.watch(aiReceiptProvider).value ?? AiProvider.none;
    final aiOnly = !hasOcr && ai != AiProvider.none;
    final canScan = hasOcr || aiOnly;
    return SafeArea(
      // Küçük telefonda ya da büyük yazı boyutunda pencereye sığmayabilir
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              enabled: canScan,
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Kamerayla tara'),
              subtitle: Text(
                canScan
                    ? 'Fişi düz bir zemine koy, tamamı kadraja girsin'
                    : 'Yalnızca Android/iOS uygulamasında',
              ),
              onTap: () => Navigator.pop(context, 'camera'),
            ),
            ListTile(
              enabled: canScan,
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Galeriden seç'),
              subtitle: aiOnly ? const Text('Fotoğraf, onayınla yapay zekâya okutulur') : null,
              onTap: () => Navigator.pop(context, 'gallery'),
            ),
            ListTile(
              leading: const Icon(Icons.content_paste),
              title: const Text('Fiş metnini yapıştır'),
              subtitle: const Text('Başka bir OCR aracının çıktısı ya da elle yazılmış fiş'),
              onTap: () => Navigator.pop(context, 'paste'),
            ),
          ],
        ),
      ),
    );
  }
}

/// [task] sürerken kapatılamayan bekleme diyaloğu gösterir.
Future<T> _withProgress<T>(BuildContext context, String message, Future<T> Function() task) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            const CircularProgressIndicator(),
            const SizedBox(width: 20),
            Expanded(child: Text(message)),
          ],
        ),
      ),
    ),
  );
  try {
    return await task();
  } finally {
    navigator.pop();
  }
}

void _showMessage(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

/// Seçilen fotoğrafın yolu; vazgeçilirse ya da fotoğraf alınamazsa (mesaj gösterilir) `null`.
Future<String?> _pickImage(BuildContext context, WidgetRef ref, ImageSource source) async {
  try {
    return await ref.read(pickReceiptImageProvider)(source);
  } catch (e) {
    // Ör. galeride hâlâ görünen ama silinmiş fotoğraf ya da verilmeyen kamera izni
    debugPrint('Fotoğraf alınamadı: $e');
    if (context.mounted) {
      _showMessage(
        context,
        source == ImageSource.camera
            ? 'Kamera açılamadı. Kamera iznini kontrol et.'
            : 'Bu fotoğraf açılamadı. Başka bir fotoğraf seç.',
      );
    }
    return null;
  }
}

Future<ParsedReceipt?> _scan(
  BuildContext context,
  WidgetRef ref,
  ReceiptOcr? ocr,
  ImageSource source,
) async {
  final path = await _pickImage(context, ref, source);
  if (path == null || !context.mounted) return null;
  // Genellikle pencere açıkken öğrenilmiştir; sunucu yavaşsa cihazdaki okuma bekletilmez
  final ai = await ref
      .read(aiReceiptProvider.future)
      .timeout(const Duration(seconds: 3), onTimeout: () => AiProvider.none);
  if (!context.mounted) return null;

  ParsedReceipt? local;
  TextRegion? region;
  Uint8List? image;
  if (ai != AiProvider.none) {
    // ML Kit okuduktan sonra dosyayı siler (KVKK); yapay zekâya gerekirse diye yalnızca
    // bellekte tutulur. Okunamazsa yapay zekâ seçeneği sunulmaz, cihazdaki okuma sürer.
    try {
      image = await ref.read(readReceiptImageProvider)(path);
    } catch (e) {
      debugPrint('Fotoğraf belleğe alınamadı: $e');
    }
    if (!context.mounted) return null;
  }

  if (ocr != null) {
    OcrResult? result;
    try {
      result = await _withProgress(context, 'Fiş okunuyor…', () => ocr.recognize(path));
    } catch (e) {
      debugPrint('OCR hatası: $e');
    }
    if (!context.mounted) return null;
    if (result != null) {
      local = const ReceiptParser().parseOcr(result.lines);
      region = textRegion(result.lines);
      debugPrint(
        'OCR: ${result.lines.length} satır, ${result.elapsedMs} ms, '
        '${local.items.length} kalem, toplam ${local.totalKurus}',
      );
      if (local.items.isNotEmpty && local.isConsistent) return local;
    }
    if (image == null && result == null) {
      _showMessage(context, 'Fiş okunamadı. Lütfen tekrar dene.');
      return null;
    }
  } else if (image == null) {
    _showMessage(context, 'Fotoğraf açılamadı. Lütfen tekrar dene.');
    return null;
  }

  final draft = (local?.items.isNotEmpty ?? false) ? local : null;
  if (image != null) {
    final choice = await showDialog<_AiChoice>(
      context: context,
      builder: (_) => _AiConsentDialog(provider: ai, afterOcr: ocr != null, hasDraft: draft != null),
    );
    if (!context.mounted) return null;
    switch (choice) {
      case null:
        return null;
      case _AiChoice.keepDraft:
        return draft;
      case _AiChoice.send:
        final photo = image;
        try {
          return await _withProgress(
            context,
            'Yapay zekâ fişi okuyor…',
            () => ref.read(aiReceiptRepositoryProvider).read(photo, region: region),
          );
        } on ApiException catch (e) {
          if (!context.mounted) return null;
          // Cihazın okuduğu taslak varsa kaybolmaz; farkı düzeltme ekranı gösterir
          _showMessage(
            context,
            draft == null ? e.message : '${e.message} Cihazda okunan kalemler açıldı.',
          );
          return draft;
        }
    }
  }
  if (draft != null) return draft;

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

enum _AiChoice { send, keepDraft }

/// Fotoğraf cihazdan çıkmadan ÖNCE, her fotoğraf için ayrı sorulur (docs/guvenlik.md, KVKK).
class _AiConsentDialog extends StatelessWidget {
  const _AiConsentDialog({
    required this.provider,
    required this.afterOcr,
    required this.hasDraft,
  });

  final AiProvider provider;

  /// Cihazdaki okuma denendi ve yetmedi.
  final bool afterOcr;

  /// Cihazın okuduğu, toplamı tutmayan kalemler var.
  final bool hasDraft;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(afterOcr ? 'Fiş tam okunamadı' : 'Yapay zekâ ile okunsun mu?'),
      scrollable: true,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (afterOcr) ...[
            Text(
              hasDraft
                  ? 'Okunan kalemler fiş toplamıyla doğrulanamadı. Fotoğrafı yapay zekâya '
                        'okutabilir ya da kalemleri kendin düzeltebilirsin.'
                  : 'Telefon fişteki kalemleri bulamadı. Fotoğrafı yapay zekâya okutabilirsin.',
            ),
            const SizedBox(height: 12),
          ],
          Text(
            provider == AiProvider.server
                ? 'Fotoğraf, okunması için uygulamanın kendi sunucusuna gönderilir ve oradaki '
                      'yapay zekâ modeliyle okunur. Başka bir şirkete gitmez ve saklanmaz. '
                      'Okuma yarım dakikayı bulabilir.'
                : 'Fotoğraf, okunması için Google’ın Gemini hizmetine gönderilir. Google bu '
                      'fotoğrafı ürünlerini geliştirmek için kullanabilir ve çalışanları '
                      'inceleyebilir. Bizim sunucumuzda saklanmaz.',
          ),
          const SizedBox(height: 12),
          const Text(
            'Fişte ad, telefon ya da kart numarası görünüyorsa gönderme.',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
        if (hasDraft)
          TextButton(
            onPressed: () => Navigator.pop(context, _AiChoice.keepDraft),
            child: const Text('Kendim düzelteyim'),
          ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _AiChoice.send),
          child: const Text('Gönder ve oku'),
        ),
      ],
    );
  }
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
