import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// Halaman WebView untuk menampilkan kuitansi pembayaran resmi,
/// mengikuti struktur Modul WebView dosen (JavaScript enabled,
/// loading indicator, dan dukungan tombol kembali canGoBack/goBack).
class ReceiptWebViewScreen extends StatefulWidget {
  const ReceiptWebViewScreen({
    super.key,
    required this.url,
    this.title = 'Kuitansi Pembayaran',
  });

  final String url;
  final String title;

  @override
  State<ReceiptWebViewScreen> createState() => _ReceiptWebViewScreenState();
}

class _ReceiptWebViewScreenState extends State<ReceiptWebViewScreen> {
  late final WebViewController _controller;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            if (mounted) setState(() => _loading = true);
          },
          onPageFinished: (_) {
            if (mounted) setState(() => _loading = false);
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.url));
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _controller.canGoBack()) {
          await _controller.goBack();
        } else if (context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.title),
          actions: [
            IconButton(
              tooltip: 'Muat ulang',
              onPressed: () => _controller.reload(),
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        body: Stack(
          children: [
            WebViewWidget(controller: _controller),
            if (_loading)
              const LinearProgressIndicator(minHeight: 3),
          ],
        ),
      ),
    );
  }
}

