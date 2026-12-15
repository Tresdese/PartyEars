import 'package:flutter_test/flutter_test.dart';
import 'package:partyears_frontend/features/voice/par_voz.dart';

void main() {
  test('sin clave de TURN solo usa STUN', () {
    expect(ParWebRtc.servidoresIce(clave: ''), [
      {'urls': 'stun:stun.l.google.com:19302'},
    ]);
  });

  test('con clave agrega el TURN por TCP en el 443, el 3478 y la LAN', () {
    final turn = ParWebRtc.servidoresIce(usuario: 'u', clave: 'c').last;
    expect(turn['urls'], [
      'turn:tresdesevpn.ddns.net:443?transport=tcp',
      'turn:tresdesevpn.ddns.net:3478?transport=tcp',
      'turn:192.168.1.75:3478?transport=tcp',
    ]);
    expect(turn['username'], 'u');
    expect(turn['credential'], 'c');
  });
}
