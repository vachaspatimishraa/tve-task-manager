import 'dart:typed_data';
import 'package:url_launcher/url_launcher.dart';

/// Triggers a browser download/open for web targets without dart:io.
Future<String> saveAndOpenBytes(
  String fileName,
  List<int> bytes, {
  String mimeType = 'application/octet-stream',
}) async {
  final uri = Uri.dataFromBytes(Uint8List.fromList(bytes), mimeType: mimeType);
  await launchUrl(uri, mode: LaunchMode.platformDefault);
  return fileName;
}
