import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'app/party_ears_app.dart';
import 'core/network/certificado.dart';
import 'core/network/perfil.dart';
import 'core/network/red.dart';
import 'features/party/sincronizacion.dart';
import 'features/queue/mi_cola.dart';

Future<void> main() async {
    WidgetsFlutterBinding.ensureInitialized();
    MediaKit.ensureInitialized();
    await Perfil.elegir();
    await CertificadoServidor.confiar();
    await Red.iniciar();
    await RetrasoAudio.cargar();
    await ReproduccionAutomatica.cargar();
    runApp(const PartyEarsApp());
}