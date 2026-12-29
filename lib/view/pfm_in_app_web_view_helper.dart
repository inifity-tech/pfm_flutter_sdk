import 'package:pfm_sdk_flutter/helper/web_view_settings_helper.dart';
import 'package:pfm_sdk_flutter/model/event_response.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

/// Hosts the in-app WebView for the PFM SDK.
///
/// This is a [StatefulWidget] on purpose: the WebView key and controller are
/// held in [State] so they are created ONCE and stay stable across rebuilds.
/// When this was a StatelessWidget, `GlobalKey _webViewKey = GlobalKey()` was a
/// field initializer that produced a NEW key on every construction, so any
/// parent rebuild (keyboard close after OTP autofill, notification-shade
/// pull-down, app resume) changed the InAppWebView's key and forced Flutter to
/// destroy and recreate the native WebView — reloading the page and bouncing
/// the user out of an in-progress AA consent.
class PFMInAppWebViewWidget extends StatefulWidget {
  final String initialUrl;
  final Function(dynamic) onClosed;
  final Function(dynamic) onError;

  const PFMInAppWebViewWidget({
    super.key,
    required this.initialUrl,
    required this.onClosed,
    required this.onError,
  });

  @override
  State<PFMInAppWebViewWidget> createState() => _PFMInAppWebViewWidgetState();
}

class _PFMInAppWebViewWidgetState extends State<PFMInAppWebViewWidget> {
  // Stable across rebuilds — created once with the State.
  final GlobalKey _webViewKey = GlobalKey();
  final ValueNotifier<InAppWebViewController?> _webViewController =
      ValueNotifier(null);

  @override
  void dispose() {
    _webViewController.dispose();
    super.dispose();
  }

  // SDK Event Handling
  void _handleSdkEvents(String url, BuildContext context) {
    try {
      final uri = Uri.parse(url);
      if (url.contains('/close')) {
        final message = uri.queryParameters['message'];
        final status = uri.queryParameters['status'];
        final statusCode = uri.queryParameters['status_code'];
        if (status == "ERROR") {
          widget.onError.call(
            EventResponse(
                    status: 'ERROR',
                    message: message,
                    eventType: "PFM_SDK_CALLBACK",
                    statusCode: statusCode)
                .toJson(),
          );
        } else if (url.contains('CLOSED')) {
          widget.onClosed.call(EventResponse(
                  status: 'CLOSED',
                  message: message,
                  eventType: "PFM_SDK_CALLBACK",
                  statusCode: statusCode)
              .toJson());
        }
      }
    } catch (e) {
      widget.onError.call(
        EventResponse(
                status: 'ERROR',
                eventType: "PFM_SDK_CALLBACK",
                message: e.toString())
            .toJson(),
      );
    } finally {
      Navigator.pop(context);
    }
  }

  // Exit Confirmation Dialog
  Future<void> _showExitDialog(BuildContext context) async {
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Exit'),
        content: const Text('Are you sure you want to exit?'),
        actions: [
          TextButton(
            child: const Text('No'),
            onPressed: () => Navigator.of(context).pop(),
          ),
          TextButton(
            child: const Text('Yes'),
            onPressed: () {
              widget.onError.call(
                EventResponse(
                  status: 'CLOSED',
                ).toJson(),
              );
              Navigator.of(context).pop();
              Navigator.of(context).pop();
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        await _showExitDialog(context);
      },
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        body: SafeArea(
          child: Stack(
            children: [
              InAppWebView(
                key: _webViewKey,
                initialUrlRequest: URLRequest(url: WebUri(widget.initialUrl)),
                initialSettings: getWebViewOptions(),
                onWebViewCreated: (controller) {
                  _webViewController.value = controller;
                },
                shouldOverrideUrlLoading: (controller, navigationAction) async {
                  final url = navigationAction.request.url.toString();
                  print("Redirection URL ---->$url");
                  if (url.contains('/pfm/close')) {
                    _handleSdkEvents(url, context);
                    return NavigationActionPolicy.CANCEL;
                  }
                  return NavigationActionPolicy.ALLOW;
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
