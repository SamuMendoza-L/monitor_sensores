import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:monitor_sensores/screens/login_screen.dart';
import 'package:monitor_sensores/theme/app_colors.dart';

class DashboardScreen extends StatefulWidget {
  final String nombreUsuario;

  const DashboardScreen({super.key, required this.nombreUsuario});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final String baseUrl = 'http://192.168.4.1';

  int aguaValor = 4095;
  bool alertaAgua = false;
  bool alertaGas = false;
  bool puertaAbierta = false;
  bool garajeAbierto = false;
  bool conectado = false;
  bool cargandoMotor = false;

  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _consultarSensores();
    _timer = Timer.periodic(const Duration(seconds: 2), (_) {
      _consultarSensores();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _actualizarDesdeJson(Map<String, dynamic> data) {
    final bool nuevaPuerta = data['puerta_abierta'] ?? false;
    final bool nuevoGaraje = data['garaje_abierto'] ?? false;

    // Notificar si una puerta acaba de pasar de cerrada -> abierta
    if (conectado) {
      if (!puertaAbierta && nuevaPuerta) {
        _mostrarNotificacion('Notificación: La Puerta Peatonal está ABIERTA');
      }
      if (!garajeAbierto && nuevoGaraje) {
        _mostrarNotificacion('Notificación: El Portón del Garaje está ABIERTO');
      }
    }

    setState(() {
      aguaValor = data['agua_valor'] ?? 4095;
      alertaAgua = data['alerta_agua'] ?? false;
      alertaGas = data['alerta_gas'] ?? false;
      puertaAbierta = nuevaPuerta;
      garajeAbierto = nuevoGaraje;
      conectado = true;
    });
  }

  Future<void> _consultarSensores() async {
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/api/sensores'))
          .timeout(const Duration(seconds: 2));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        _actualizarDesdeJson(data);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          conectado = false;
        });
      }
    }
  }

  Future<void> _cambiarEstadoAcceso({
    required String endpoint,
    required bool estadoActual,
    required bool estadoDeseado,
    required String nombreAcceso,
  }) async {
    if (estadoActual == estadoDeseado) {
      _mostrarNotificacion(
        '$nombreAcceso ya se encuentra ${estadoDeseado ? "abierta" : "cerrada"}.',
      );
      return;
    }

    setState(() => cargandoMotor = true);

    try {
      final response = await http
          .get(Uri.parse('$baseUrl$endpoint'))
          .timeout(const Duration(seconds: 3));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        _actualizarDesdeJson(data);
      }
    } catch (_) {
      _mostrarNotificacion(
        'No se pudo comunicar con el ESP32-C3 para mover $nombreAcceso.',
        esError: true,
      );
    } finally {
      if (mounted) {
        setState(() => cargandoMotor = false);
      }
    }
  }

  void _mostrarNotificacion(String mensaje, {bool esError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              esError ? Icons.error_outline : Icons.notifications_active_rounded,
              color: Colors.white,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                mensaje,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        backgroundColor: esError ? AppColors.danger : AppColors.primaryDark,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  void _mostrarOpcionesPuerta({
    required String titulo,
    required String endpoint,
    required bool estaAbierta,
    required IconData iconoAbierto,
    required IconData iconoCerrado,
  }) {
    if (!conectado) {
      _mostrarNotificacion(
        'Conéctate primero a la red Wi-Fi Monitor_IoT_Samuel.',
        esError: true,
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.cardBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 18),
                  decoration: BoxDecoration(
                    color: AppColors.divider,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Icon(
                  estaAbierta ? iconoAbierto : iconoCerrado,
                  size: 42,
                  color: estaAbierta ? AppColors.warning : AppColors.primaryDark,
                ),
                const SizedBox(height: 10),
                Text(
                  titulo,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Estado actual: ${estaAbierta ? "ABIERTA" : "CERRADA"}',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: estaAbierta ? AppColors.warning : AppColors.accent,
                  ),
                ),
                const SizedBox(height: 22),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: estaAbierta
                            ? null
                            : () {
                                Navigator.pop(sheetContext);
                                _cambiarEstadoAcceso(
                                  endpoint: endpoint,
                                  estadoActual: estaAbierta,
                                  estadoDeseado: true,
                                  nombreAcceso: titulo,
                                );
                              },
                        icon: const Icon(Icons.lock_open_rounded),
                        label: const Text('Abrir'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primaryDark,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: !estaAbierta
                            ? null
                            : () {
                                Navigator.pop(sheetContext);
                                _cambiarEstadoAcceso(
                                  endpoint: endpoint,
                                  estadoActual: estaAbierta,
                                  estadoDeseado: false,
                                  nombreAcceso: titulo,
                                );
                              },
                        icon: const Icon(Icons.lock_outline_rounded),
                        label: const Text('Cerrar'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _cerrarSesion() {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool hayPeligro = alertaAgua || alertaGas;
    final bool hayPuertaAbierta = puertaAbierta || garajeAbierto;

    return Scaffold(
      backgroundColor:
          hayPeligro ? AppColors.dangerLight : AppColors.scaffoldBg,
      appBar: AppBar(
        backgroundColor:
            hayPeligro ? AppColors.danger : AppColors.primaryDark,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.person_outline, size: 16),
                  const SizedBox(width: 6),
                  Text(
                    widget.nombreUsuario,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 4),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: conectado
                  ? AppColors.accent.withValues(alpha: 0.2)
                  : AppColors.warning.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  conectado ? Icons.wifi : Icons.wifi_off,
                  size: 16,
                  color: conectado ? AppColors.light : AppColors.warning,
                ),
                const SizedBox(width: 4),
                Text(
                  conectado ? 'En línea' : 'Sin señal',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: conectado ? AppColors.light : AppColors.warning,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.logout_rounded),
            tooltip: 'Cerrar sesión',
            onPressed: _cerrarSesion,
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildBannerEstado(hayPeligro, hayPuertaAbierta),
            const SizedBox(height: 20),

            // ── Sección de Sensores ──
            const Padding(
              padding: EdgeInsets.only(left: 4, bottom: 12),
              child: Text(
                'Sensores activos',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            _buildItemCard(
              titulo: 'Sensor de Agua / Fugas',
              subtitulo: 'Lectura analógica: $aguaValor / 4095',
              estadoTexto: alertaAgua ? '¡FUGA DETECTADA!' : 'Sin humedad',
              estadoColor: alertaAgua ? AppColors.danger : AppColors.accent,
              resaltarAlerta: alertaAgua,
              colorAlerta: AppColors.danger,
              fondoAlerta: AppColors.dangerLight,
              icono: Icons.water_drop,
            ),
            const SizedBox(height: 14),
            _buildItemCard(
              titulo: 'Sensor de Gas (FC-22)',
              subtitulo: 'Detección digital por umbral',
              estadoTexto: alertaGas ? '¡GAS DETECTADO!' : 'Ambiente seguro',
              estadoColor: alertaGas ? AppColors.danger : AppColors.accent,
              resaltarAlerta: alertaGas,
              colorAlerta: AppColors.danger,
              fondoAlerta: AppColors.dangerLight,
              icono: Icons.air,
            ),

            const SizedBox(height: 24),

            // ── Sección de Motores / Puertas ──
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Control de accesos',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  if (cargandoMotor)
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                ],
              ),
            ),
            _buildItemCard(
              titulo: 'Puerta Peatonal',
              subtitulo: 'Servomotor SG90 (Pin 5) • Toca para controlar',
              estadoTexto: puertaAbierta ? 'ABIERTA' : 'CERRADA',
              estadoColor:
                  puertaAbierta ? AppColors.warning : AppColors.accent,
              resaltarAlerta: puertaAbierta,
              colorAlerta: AppColors.warning,
              fondoAlerta: AppColors.warningLight,
              icono: puertaAbierta
                  ? Icons.door_front_door_outlined
                  : Icons.door_front_door,
              mostrarChevron: true,
              onTap: () => _mostrarOpcionesPuerta(
                titulo: 'Puerta Peatonal',
                endpoint: '/api/puerta',
                estaAbierta: puertaAbierta,
                iconoAbierto: Icons.door_front_door_outlined,
                iconoCerrado: Icons.door_front_door,
              ),
            ),
            const SizedBox(height: 14),
            _buildItemCard(
              titulo: 'Portón Garaje',
              subtitulo: 'Servomotor SG90 (Pin 6) • Toca para controlar',
              estadoTexto: garajeAbierto ? 'ABIERTO' : 'CERRADO',
              estadoColor:
                  garajeAbierto ? AppColors.warning : AppColors.accent,
              resaltarAlerta: garajeAbierto,
              colorAlerta: AppColors.warning,
              fondoAlerta: AppColors.warningLight,
              icono:
                  garajeAbierto ? Icons.garage_outlined : Icons.garage_rounded,
              mostrarChevron: true,
              onTap: () => _mostrarOpcionesPuerta(
                titulo: 'Portón Garaje',
                endpoint: '/api/garaje',
                estaAbierta: garajeAbierto,
                iconoAbierto: Icons.garage_outlined,
                iconoCerrado: Icons.garage_rounded,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBannerEstado(bool hayPeligro, bool hayPuertaAbierta) {
    if (!conectado) {
      return Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: AppColors.warningLight,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: AppColors.warning.withValues(alpha: 0.3),
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.warning.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.wifi_off_rounded,
                color: AppColors.warning,
                size: 24,
              ),
            ),
            const SizedBox(width: 14),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Buscando conexión…',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Verifica que el celular esté en el mismo Wi-Fi del ESP32-C3.',
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    // Construir mensaje según prioridad: Peligro > Puerta abierta > Todo en orden
    String textoBanner = 'Sistema en línea\nTodo en orden ✓';
    IconData iconoBanner = Icons.verified_user_outlined;
    List<Color> coloresGradiente = [AppColors.primaryDark, AppColors.primary];
    Color colorSombra = AppColors.primary;

    if (hayPeligro) {
      textoBanner = '¡ALERTA CRÍTICA ACTIVA!\nRevisa los sensores.';
      iconoBanner = Icons.warning_amber_rounded;
      coloresGradiente = [
        AppColors.danger,
        AppColors.danger.withValues(alpha: 0.85),
      ];
      colorSombra = AppColors.danger;
    } else if (hayPuertaAbierta) {
      final List<String> abiertas = [];
      if (puertaAbierta) abiertas.add('Puerta Peatonal');
      if (garajeAbierto) abiertas.add('Garaje');
      textoBanner = 'Aviso de seguridad\nAbierto: ${abiertas.join(" y ")}';
      iconoBanner = Icons.notifications_active_rounded;
      coloresGradiente = [
        const Color(0xFFF57C00),
        AppColors.warning,
      ];
      colorSombra = AppColors.warning;
    }

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: coloresGradiente,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: colorSombra.withValues(alpha: 0.3),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: Icon(
              iconoBanner,
              color: Colors.white,
              size: 26,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              textoBanner,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w700,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildItemCard({
    required String titulo,
    required String subtitulo,
    required String estadoTexto,
    required Color estadoColor,
    required bool resaltarAlerta,
    required Color colorAlerta,
    required Color fondoAlerta,
    required IconData icono,
    bool mostrarChevron = false,
    VoidCallback? onTap,
  }) {
    return Material(
      color: resaltarAlerta ? fondoAlerta : AppColors.cardBg,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: resaltarAlerta
                ? Border.all(
                    color: colorAlerta.withValues(alpha: 0.4),
                    width: 1.5,
                  )
                : null,
            boxShadow: [
              BoxShadow(
                color: (resaltarAlerta ? colorAlerta : Colors.black)
                    .withValues(alpha: 0.06),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: resaltarAlerta
                        ? colorAlerta.withValues(alpha: 0.14)
                        : AppColors.surfaceLight.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(
                    icono,
                    size: 28,
                    color: resaltarAlerta ? colorAlerta : AppColors.primaryDark,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        titulo,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: estadoColor.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          estadoTexto,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: estadoColor,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitulo,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                if (mostrarChevron)
                  const Icon(
                    Icons.touch_app_rounded,
                    color: AppColors.textSecondary,
                    size: 22,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}