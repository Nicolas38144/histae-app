import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/network/api_client.dart';
import '../../auth/domain/authenticated_session.dart';
import '../data/legal_document_opener.dart';
import '../data/legal_repository.dart';
import '../domain/consent_state.dart';
import 'consent_strings.dart';

Future<bool> readLegalDocument(
  BuildContext context,
  SessionReader session,
  PublicConsent consent, {
  DocumentOpener opener = openLegalDocument,
}) async {
  if (consent.documentSha256 == null || session is! SessionApi) {
    final url = Uri.tryParse(consent.documentUrl);
    if (url == null ||
        url.scheme != 'https' ||
        url.host.isEmpty ||
        url.userInfo.isNotEmpty) {
      return false;
    }
    return opener(url);
  }
  await Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) =>
          _LegalReader(document: consent, repository: LegalRepository(session)),
    ),
  );
  return true;
}

class _LegalReader extends StatefulWidget {
  const _LegalReader({required this.document, required this.repository});
  final PublicConsent document;
  final LegalRepository repository;
  @override
  State<_LegalReader> createState() => _LegalReaderState();
}

class _LegalReaderState extends State<_LegalReader> {
  final _scope = RequestCancellation();
  late Future<String> _text = widget.repository.read(widget.document, _scope);

  @override
  void dispose() {
    _scope.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(strings.consentTitle(widget.document.type))),
      body: SafeArea(
        child: FutureBuilder<String>(
          future: _text,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(strings.openDocumentError),
                    TextButton(
                      onPressed: () => setState(() {
                        _text = widget.repository.read(widget.document, _scope);
                      }),
                      child: Text(strings.retry),
                    ),
                  ],
                ),
              );
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            return Markdown(
              data: snapshot.requireData,
              selectable: true,
              imageBuilder: (_, _, alt) => Text(alt ?? ''),
              onTapLink: (_, href, _) async {
                final uri = Uri.tryParse(href ?? '');
                if (uri != null &&
                    uri.scheme == 'https' &&
                    uri.host.isNotEmpty &&
                    uri.userInfo.isEmpty) {
                  await openLegalDocument(uri);
                }
              },
            );
          },
        ),
      ),
    );
  }
}
