import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'api.dart';
import 'native.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';

/// The Cloudflare sign-in: its own page, in a browser view. The app only reads the
/// cookie that comes out of it.
class SignInView extends StatefulWidget {
  final Store store;
  const SignInView({super.key, required this.store});
  @override
  State<SignInView> createState() => _SignInViewState();
}

class _SignInViewState extends State<SignInView> {
  final _host = Uri.parse(kServer).host;
  bool _loading = true, _failed = false, _checking = false;
  late final _web = WebViewController()
    ..setJavaScriptMode(JavaScriptMode.unrestricted)
    ..setNavigationDelegate(NavigationDelegate(
      onPageStarted: (_) => _set(loading: true),
      onPageFinished: (url) { _set(loading: false); _check(url); },
      onWebResourceError: (e) { if (e.isForMainFrame ?? false) _set(loading: false, failed: true); },
    ));

  @override
  void initState() { super.initState(); _open(); }
  void _set({bool? loading, bool? failed}) {
    if (mounted) setState(() { _loading = loading ?? _loading; _failed = failed ?? _failed; });
  }
  void _open() {
    _set(loading: true, failed: false);
    _web.loadRequest(Api.uri('/api/version'));     // where the sign-in leads back to
  }

  Future<void> _check(String url) async {
    final u = Uri.tryParse(url);
    if (_checking || _failed || u == null || u.host != _host || u.path.startsWith('/cdn-cgi/')) return;
    _checking = true;
    final cookie = await Native.cookies(kServer);
    if (cookie.contains('CF_Authorization=')) await widget.store.signedIn();
    _checking = false;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Scaffold(body: SafeArea(child: Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(20, 18, 20, 12), child: Column(children: [
        const Text('Sign in to TouchingSounds', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text('Enter your email address, then the code you get by email.', textAlign: TextAlign.center, style: TextStyle(color: c.dim)),
      ])),
      SizedBox(height: 3, child: _loading ? LinearProgressIndicator(color: c.accent, backgroundColor: c.surface2) : null),
      Expanded(child: _failed
          ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text("Can't reach the sign-in page. Check your internet connection.", textAlign: TextAlign.center, style: TextStyle(color: c.dim)),
              const SizedBox(height: 14), SheetBtn('Try again', main: true, onTap: _open),
            ]))
          : WebViewWidget(controller: _web)),
    ])));
  }
}
