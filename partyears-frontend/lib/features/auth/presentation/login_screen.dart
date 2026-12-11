import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../app/navigation/main_shell.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/red.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/common.dart';
import '../../party/data/party_service.dart';
import 'register_screen.dart';

class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final compact = isCompact(context);
    return Scaffold(
      body: Stack(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!compact) const Expanded(flex: 8, child: _BrandPanel()),
              Expanded(
                flex: 7,
                child: Center(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.all(compact ? 24 : 40),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 410),
                      child: const _LoginForm(),
                    ),
                  ),
                ),
              ),
            ],
          ),
          // Out of sight on purpose: only whoever sets up the demo needs to change the server.
          SafeArea(
            child: Align(
              alignment: Alignment.topRight,
              // Locked while logging in: the answer would bring the old server's tokens to the new one.
              child: ValueListenableBuilder<bool>(
                valueListenable: _iniciandoSesion,
                builder: (context, iniciando, _) => IconButton(
                  tooltip: 'Cambiar servidor',
                  icon: const Icon(Icons.more_vert, color: AppColors.muted),
                  onPressed: iniciando ? null : () => _cambiarServidor(context),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

final _iniciandoSesion = ValueNotifier(false);

// Release packages only talk https: over plain http the password would travel readable.
const _servidores = {
  if (!kReleaseMode) 'localhost': 'localhost',
  'tresdesevpn.ddns.net:8443': 'https://tresdesevpn.ddns.net:8443',
  // The same server from its own LAN or the VPN: the router may not route its public name back in.
  '192.168.1.75:8443': 'https://192.168.1.75:8443',
};

Future<void> _cambiarServidor(BuildContext context) async {
  final elegido = await showDialog<String>(
    context: context,
    builder: (_) => const _SelectorServidor(),
  );
  if (elegido == null || elegido == Red.instancia.servidor) return;
  // The saved party code belongs to the old backend's database session.
  await PartyService.olvidar();
  await Red.instancia.cambiarServidor(elegido);
  if (context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Servidor: $elegido')));
  }
}

class _SelectorServidor extends StatelessWidget {
  const _SelectorServidor();

  @override
  Widget build(BuildContext context) {
    final actual = Red.instancia.servidor;
    final personalizado = !_servidores.containsValue(actual);
    return SimpleDialog(
      title: const Text('Servidor de PartyEars'),
      children: [
        for (final MapEntry(key: nombre, value: servidor)
            in _servidores.entries)
          ListTile(
            title: Text(nombre),
            trailing: servidor == actual ? const Icon(Icons.check) : null,
            onTap: () => Navigator.of(context).pop(servidor),
          ),
        ListTile(
          title: const Text('Personalizada'),
          subtitle: personalizado ? Text(actual) : null,
          trailing: personalizado ? const Icon(Icons.check) : null,
          onTap: () async {
            final escrito = await showDialog<String>(
              context: context,
              builder: (_) =>
                  _DialogoServidor(inicial: personalizado ? actual : ''),
            );
            if (escrito != null && context.mounted) {
              Navigator.of(context).pop(escrito);
            }
          },
        ),
      ],
    );
  }
}

class _BrandPanel extends StatelessWidget {
  const _BrandPanel();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(-0.1, 0),
          radius: 1.0,
          colors: [Color(0xFF34265E), Color(0xFF15122A)],
        ),
      ),
      child: Stack(
        children: [
          for (final size in [760.0, 600.0, 460.0])
            OverflowBox(
              alignment: const Alignment(-0.1, -0.05),
              maxWidth: double.infinity,
              maxHeight: double.infinity,
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.03),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(64, 40, 64, 40),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const AppLogo(),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.06),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'MÚSICA · AMIGOS · VOZ',
                            style: TextStyle(
                              color: Color(0xFFD8CCFF),
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        const Text('Escucha la música.', style: _headlineStyle),
                        Text(
                          'Vive el momento.',
                          style: _headlineStyle.copyWith(
                            color: AppColors.primaryLight,
                          ),
                        ),
                        const SizedBox(height: 20),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 380),
                          child: const Text(
                            'Tu espacio para escuchar canciones, crear salas y '
                            'conectar por voz con quienes más disfrutas.',
                            style: TextStyle(
                              color: Color(0xFFC4C0D8),
                              fontSize: 15,
                              height: 1.5,
                            ),
                          ),
                        ),
                        const SizedBox(height: 40),
                        const WaveBars(),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static const _headlineStyle = TextStyle(
    fontSize: 52,
    fontWeight: FontWeight.w800,
    letterSpacing: -1.5,
    height: 1.05,
  );
}

/// Owns its text field controller: disposing it right after showDialog returned crashed the
/// app, because the dialog still builds the field while its closing animation runs.
class _DialogoServidor extends StatefulWidget {
  const _DialogoServidor({required this.inicial});

  final String inicial;

  @override
  State<_DialogoServidor> createState() => _DialogoServidorState();
}

class _DialogoServidorState extends State<_DialogoServidor> {
  late final _campo = TextEditingController(text: widget.inicial);
  bool _invalido = false;

  void _guardar() {
    final servidor = servidorDeTexto(_campo.text);
    if (servidor.isEmpty) {
      setState(() => _invalido = true);
    } else {
      Navigator.of(context).pop(servidor);
    }
  }

  @override
  void dispose() {
    _campo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Dirección personalizada'),
      content: TextField(
        controller: _campo,
        autofocus: true,
        keyboardType: TextInputType.url,
        decoration: InputDecoration(
          labelText: 'https://IP:puerto del servidor o IP de una PC',
          hintText: 'https://192.168.1.75:8443',
          errorText: _invalido
              ? (kReleaseMode
                    ? 'Formato: https://192.168.1.75:8443'
                    : 'Formato: https://192.168.1.75:8443 o 192.168.1.75')
              : null,
        ),
        onChanged: (_) {
          if (_invalido) setState(() => _invalido = false);
        },
        onSubmitted: (_) => _guardar(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(onPressed: _guardar, child: const Text('Guardar')),
      ],
    );
  }
}

class _LoginForm extends StatefulWidget {
  const _LoginForm();

  @override
  State<_LoginForm> createState() => _LoginFormState();
}

class _LoginFormState extends State<_LoginForm> {
  final _correo = TextEditingController();
  final _contrasena = TextEditingController();
  bool get _enviando => _iniciandoSesion.value;

  @override
  void dispose() {
    _correo.dispose();
    _contrasena.dispose();
    super.dispose();
  }

  void _showPending(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  // CU-02: api_client keeps the tokens of a successful /login, so here only navigate.
  Future<void> _entrar() async {
    setState(() => _iniciandoSesion.value = true);
    try {
      await iniciarSesion(_correo.text, _contrasena.text);
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(builder: (_) => const MainShell()),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      _showPending(context, e.mensaje);
    } finally {
      _iniciandoSesion.value = false;
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    const labelStyle = TextStyle(fontSize: 12, fontWeight: FontWeight.w600);
    return AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (isCompact(context)) ...[
            const AppLogo(),
            const SizedBox(height: 32),
          ],
          const PageHeader(
            eyebrow: 'Bienvenido a PartyEars',
            title: 'Inicia sesión',
            subtitle: 'Ingresa para volver a tu música y tus Parties.',
          ),
          const SizedBox(height: 32),
          const Text('Correo electrónico', style: labelStyle),
          const SizedBox(height: 8),
          TextField(
            controller: _correo,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(hintText: 'tu@correo.com'),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Expanded(child: Text('Contraseña', style: labelStyle)),
              TextButton(
                onPressed: () => _showPending(
                  context,
                  'Recuperar contraseña todavía no está disponible',
                ),
                child: const Text(
                  '¿La olvidaste?',
                  style: TextStyle(fontSize: 12),
                ),
              ),
            ],
          ),
          TextField(
            controller: _contrasena,
            obscureText: true,
            autofillHints: const [AutofillHints.password],
            onSubmitted: (_) => _enviando ? null : _entrar(),
            decoration: const InputDecoration(hintText: '••••••••'),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _enviando ? null : _entrar,
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(child: Text('Entrar a PartyEars')),
                SizedBox(width: 8),
                Icon(Icons.arrow_forward, size: 18),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const Divider(),
          const SizedBox(height: 16),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text(
                '¿Aún no tienes cuenta?',
                style: TextStyle(color: AppColors.muted, fontSize: 13),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const RegisterScreen(),
                  ),
                ),
                child: const Text('Crear una cuenta'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Lo que se guarda como servidor: "https://host:puerto" del servidor desplegado, o solo la IP
/// de una PC de desarrollo (http con un puerto por servicio). Vacío si no es válido.
String servidorDeTexto(String texto, {bool soloHttps = kReleaseMode}) {
  final limpio = texto.trim();
  final uri = Uri.tryParse(limpio.contains('://') ? limpio : 'http://$limpio');
  if (uri == null ||
      !{'http', 'https'}.contains(uri.scheme) ||
      !_hostValido.hasMatch(uri.host)) {
    return '';
  }
  if (uri.hasPort && (uri.port < 1 || uri.port > 65535)) return '';
  if (soloHttps && uri.scheme != 'https') return '';
  // The port only counts for https: in development each service has its own fixed port.
  if (uri.scheme == 'http') return uri.host;
  return uri.hasPort
      ? 'https://${uri.host}:${uri.port}'
      : 'https://${uri.host}';
}

final _hostValido = RegExp(
  r'^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)*$',
);

/// CU-02. Lanza ApiException con el mensaje del servidor si el correo o la contraseña fallan.
Future<void> iniciarSesion(String correo, String contrasena) async {
  await Red.instancia.api.post(
    Servicio.auth,
    '/login',
    cuerpo: {'correo': correo.trim(), 'contrasena': contrasena},
    autenticado: false,
  );
}
