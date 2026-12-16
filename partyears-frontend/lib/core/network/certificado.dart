import 'dart:io';

import 'package:flutter/services.dart';

/// Autoridad de certificados del servidor (T-22). El servidor no tiene dominio público, así
/// que su HTTPS lo firma una autoridad propia; la app la trae consigo para no tener que
/// instalarla a mano en cada dispositivo.
class CertificadoServidor {
    static const _asset = 'assets/partyears-ca.crt';

    /// Archivo con la autoridad, para el reproductor (mpv lee certificados de un archivo).
    static String? ruta;

    /// La misma autoridad en bytes, para el canal gRPC (no usa el contexto por defecto).
    static List<int>? bytes;

    static Future<void> confiar() async {
        final bytes = (await rootBundle.load(_asset)).buffer.asUint8List();
        CertificadoServidor.bytes = bytes;
        try {
            // Default context instead of a client of its own: package:http and the WebSocket
            // both create their HttpClient from it.
            SecurityContext.defaultContext.setTrustedCertificatesBytes(bytes);
        } on TlsException {
            // Already added (hot restart keeps the context): nothing to do.
        }
        final archivo = File('${Directory.systemTemp.path}/partyears-ca.crt');
        await archivo.writeAsBytes(bytes, flush: true);
        ruta = archivo.path;
    }
}
