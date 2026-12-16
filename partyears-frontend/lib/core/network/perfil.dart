import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

/// Perfil de esta instancia de la app. En escritorio cada ventana abierta toma el primer perfil
/// libre: dos instancias en la misma computadora no comparten tokens ni ajustes, que se guardan
/// por usuario del sistema y no por instancia.
class Perfil {
    static const _maximo = 9;

    static int numero = 1;

    // Held open on purpose: the system releases the lock when the process ends, even on a crash.
    // ignore: unused_field
    static RandomAccessFile? _candado;

    /// La clave con el prefijo del perfil. El perfil 1 conserva las claves de siempre, así las
    /// sesiones guardadas antes de este cambio siguen valiendo.
    static String clave(String base) => numero == 1 ? base : 'p$numero.$base';

    /// Llamar antes de cualquier SharedPreferences.getInstance(): el prefijo solo se puede
    /// cambiar antes de abrirlas.
    static Future<void> elegir() async {
        // Android and iOS run one instance per app: always profile 1.
        if (!(Platform.isLinux || Platform.isWindows || Platform.isMacOS)) return;
        for (var n = 1; n <= _maximo; n++) {
            final libre = await _tomar(File('${Directory.systemTemp.path}/partyears-perfil-$n.lock'));
            if (libre == null) continue;
            _candado = libre;
            numero = n;
            if (n > 1) SharedPreferences.setPrefix('flutter.p$n.');
            return;
        }
        // All taken: profile 1 as before this change, sharing the session instead of not opening.
    }

    static Future<RandomAccessFile?> _tomar(File archivo) async {
        RandomAccessFile? abierto;
        try {
            // append instead of write: it never truncates a file another instance holds locked.
            abierto = await archivo.open(mode: FileMode.append);
            await abierto.lock(FileLock.exclusive);
            return abierto;
        } on FileSystemException {
            // Locked by another instance, or a file of another system user in /tmp.
            await abierto?.close();
            return null;
        }
    }
}
