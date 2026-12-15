import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:partyears_frontend/core/network/perfil.dart';
import 'package:partyears_frontend/core/network/token_store.dart';

TokensGuardados _tokens(String acceso) =>
    TokensGuardados(tokenAcceso: acceso, tokenRenovacion: 'r-$acceso', expiraEn: DateTime.utc(2030));

void main() {
    tearDown(() => Perfil.numero = 1);

    test('el perfil 1 conserva las claves de siempre', () {
        expect(Perfil.clave('token_acceso'), 'token_acceso');
        Perfil.numero = 2;
        expect(Perfil.clave('token_acceso'), 'p2.token_acceso');
    });

    test('dos instancias en la misma computadora no se pisan la sesión', () async {
        FlutterSecureStorage.setMockInitialValues({});
        final almacen = TokenStoreSeguro();

        await almacen.guardar(_tokens('ana'));
        Perfil.numero = 2;
        await almacen.guardar(_tokens('beto'));
        await almacen.borrar();

        Perfil.numero = 1;
        expect((await almacen.leer())?.tokenAcceso, 'ana');
    });
}
