// This is a generated file - do not edit.
//
// Generated from apps/interno/catalogo.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:fixnum/fixnum.dart' as $fixnum;
import 'package:protobuf/protobuf.dart' as $pb;

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

class Busqueda extends $pb.GeneratedMessage {
  factory Busqueda({
    $core.String? q,
    $core.int? pagina,
  }) {
    final result = Busqueda._();
    if (q != null) result.q = q;
    if (pagina != null) result.pagina = pagina;
    return result;
  }

  Busqueda._();

  factory Busqueda.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Busqueda()..mergeFromBuffer(data, registry);
  factory Busqueda.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Busqueda()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Busqueda',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'partyears.catalogo'),
      createEmptyInstance: Busqueda.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'q')
    ..aI(2, _omitFieldNames ? '' : 'pagina')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Busqueda clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Busqueda copyWith(void Function(Busqueda) updates) =>
      super.copyWith((message) => updates(message as Busqueda)) as Busqueda;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Busqueda() / Busqueda.new instead')
  static Busqueda create() => Busqueda._();
  static $pb.GeneratedMessage $_createMessage() => Busqueda._();
  @$core.override
  Busqueda createEmptyInstance() => Busqueda._();
  @$core.pragma('dart2js:noInline')
  static Busqueda getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Busqueda>(Busqueda.$_createMessage);
  static Busqueda? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get q => $_getSZ(0);
  @$pb.TagNumber(1)
  set q($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasQ() => $_has(0);
  @$pb.TagNumber(1)
  void clearQ() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.int get pagina => $_getIZ(1);
  @$pb.TagNumber(2)
  set pagina($core.int value) => $_setSignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPagina() => $_has(1);
  @$pb.TagNumber(2)
  void clearPagina() => $_clearField(2);
}

class Artista extends $pb.GeneratedMessage {
  factory Artista({
    $core.String? id,
    $core.String? nombre,
  }) {
    final result = Artista._();
    if (id != null) result.id = id;
    if (nombre != null) result.nombre = nombre;
    return result;
  }

  Artista._();

  factory Artista.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Artista()..mergeFromBuffer(data, registry);
  factory Artista.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Artista()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Artista',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'partyears.catalogo'),
      createEmptyInstance: Artista.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aOS(2, _omitFieldNames ? '' : 'nombre')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Artista clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Artista copyWith(void Function(Artista) updates) =>
      super.copyWith((message) => updates(message as Artista)) as Artista;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Artista() / Artista.new instead')
  static Artista create() => Artista._();
  static $pb.GeneratedMessage $_createMessage() => Artista._();
  @$core.override
  Artista createEmptyInstance() => Artista._();
  @$core.pragma('dart2js:noInline')
  static Artista getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Artista>(Artista.$_createMessage);
  static Artista? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get nombre => $_getSZ(1);
  @$pb.TagNumber(2)
  set nombre($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasNombre() => $_has(1);
  @$pb.TagNumber(2)
  void clearNombre() => $_clearField(2);
}

class Variante extends $pb.GeneratedMessage {
  factory Variante({
    $core.String? recursoAudioId,
    $core.String? tipo,
    $core.bool? disponible,
  }) {
    final result = Variante._();
    if (recursoAudioId != null) result.recursoAudioId = recursoAudioId;
    if (tipo != null) result.tipo = tipo;
    if (disponible != null) result.disponible = disponible;
    return result;
  }

  Variante._();

  factory Variante.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Variante()..mergeFromBuffer(data, registry);
  factory Variante.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Variante()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Variante',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'partyears.catalogo'),
      createEmptyInstance: Variante.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'recursoAudioId')
    ..aOS(2, _omitFieldNames ? '' : 'tipo')
    ..aOB(3, _omitFieldNames ? '' : 'disponible')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Variante clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Variante copyWith(void Function(Variante) updates) =>
      super.copyWith((message) => updates(message as Variante)) as Variante;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Variante() / Variante.new instead')
  static Variante create() => Variante._();
  static $pb.GeneratedMessage $_createMessage() => Variante._();
  @$core.override
  Variante createEmptyInstance() => Variante._();
  @$core.pragma('dart2js:noInline')
  static Variante getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Variante>(Variante.$_createMessage);
  static Variante? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get recursoAudioId => $_getSZ(0);
  @$pb.TagNumber(1)
  set recursoAudioId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRecursoAudioId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRecursoAudioId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get tipo => $_getSZ(1);
  @$pb.TagNumber(2)
  set tipo($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasTipo() => $_has(1);
  @$pb.TagNumber(2)
  void clearTipo() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.bool get disponible => $_getBF(2);
  @$pb.TagNumber(3)
  set disponible($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasDisponible() => $_has(2);
  @$pb.TagNumber(3)
  void clearDisponible() => $_clearField(3);
}

class Cancion extends $pb.GeneratedMessage {
  factory Cancion({
    $core.String? id,
    $core.String? titulo,
    $fixnum.Int64? duracionMs,
    $core.Iterable<Artista>? artistas,
    $core.Iterable<Variante>? variantes,
  }) {
    final result = Cancion._();
    if (id != null) result.id = id;
    if (titulo != null) result.titulo = titulo;
    if (duracionMs != null) result.duracionMs = duracionMs;
    if (artistas != null) result.artistas.addAll(artistas);
    if (variantes != null) result.variantes.addAll(variantes);
    return result;
  }

  Cancion._();

  factory Cancion.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Cancion()..mergeFromBuffer(data, registry);
  factory Cancion.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Cancion()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Cancion',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'partyears.catalogo'),
      createEmptyInstance: Cancion.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aOS(2, _omitFieldNames ? '' : 'titulo')
    ..aInt64(3, _omitFieldNames ? '' : 'duracionMs')
    ..pPM<Artista>(4, _omitFieldNames ? '' : 'artistas',
        subBuilder: Artista.$_createMessage)
    ..pPM<Variante>(5, _omitFieldNames ? '' : 'variantes',
        subBuilder: Variante.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Cancion clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Cancion copyWith(void Function(Cancion) updates) =>
      super.copyWith((message) => updates(message as Cancion)) as Cancion;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Cancion() / Cancion.new instead')
  static Cancion create() => Cancion._();
  static $pb.GeneratedMessage $_createMessage() => Cancion._();
  @$core.override
  Cancion createEmptyInstance() => Cancion._();
  @$core.pragma('dart2js:noInline')
  static Cancion getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Cancion>(Cancion.$_createMessage);
  static Cancion? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get titulo => $_getSZ(1);
  @$pb.TagNumber(2)
  set titulo($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasTitulo() => $_has(1);
  @$pb.TagNumber(2)
  void clearTitulo() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get duracionMs => $_getI64(2);
  @$pb.TagNumber(3)
  set duracionMs($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasDuracionMs() => $_has(2);
  @$pb.TagNumber(3)
  void clearDuracionMs() => $_clearField(3);

  @$pb.TagNumber(4)
  $pb.PbList<Artista> get artistas => $_getList(3);

  @$pb.TagNumber(5)
  $pb.PbList<Variante> get variantes => $_getList(4);
}

class PaginaCanciones extends $pb.GeneratedMessage {
  factory PaginaCanciones({
    $core.Iterable<Cancion>? resultados,
    $core.int? pagina,
    $core.int? totalPaginas,
    $core.int? total,
  }) {
    final result = PaginaCanciones._();
    if (resultados != null) result.resultados.addAll(resultados);
    if (pagina != null) result.pagina = pagina;
    if (totalPaginas != null) result.totalPaginas = totalPaginas;
    if (total != null) result.total = total;
    return result;
  }

  PaginaCanciones._();

  factory PaginaCanciones.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PaginaCanciones()..mergeFromBuffer(data, registry);
  factory PaginaCanciones.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PaginaCanciones()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PaginaCanciones',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'partyears.catalogo'),
      createEmptyInstance: PaginaCanciones.$_createMessage)
    ..pPM<Cancion>(1, _omitFieldNames ? '' : 'resultados',
        subBuilder: Cancion.$_createMessage)
    ..aI(2, _omitFieldNames ? '' : 'pagina')
    ..aI(3, _omitFieldNames ? '' : 'totalPaginas')
    ..aI(4, _omitFieldNames ? '' : 'total')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PaginaCanciones clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PaginaCanciones copyWith(void Function(PaginaCanciones) updates) =>
      super.copyWith((message) => updates(message as PaginaCanciones))
          as PaginaCanciones;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use PaginaCanciones() / PaginaCanciones.new instead')
  static PaginaCanciones create() => PaginaCanciones._();
  static $pb.GeneratedMessage $_createMessage() => PaginaCanciones._();
  @$core.override
  PaginaCanciones createEmptyInstance() => PaginaCanciones._();
  @$core.pragma('dart2js:noInline')
  static PaginaCanciones getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<PaginaCanciones>(
          PaginaCanciones.$_createMessage);
  static PaginaCanciones? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<Cancion> get resultados => $_getList(0);

  @$pb.TagNumber(2)
  $core.int get pagina => $_getIZ(1);
  @$pb.TagNumber(2)
  set pagina($core.int value) => $_setSignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPagina() => $_has(1);
  @$pb.TagNumber(2)
  void clearPagina() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.int get totalPaginas => $_getIZ(2);
  @$pb.TagNumber(3)
  set totalPaginas($core.int value) => $_setSignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasTotalPaginas() => $_has(2);
  @$pb.TagNumber(3)
  void clearTotalPaginas() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.int get total => $_getIZ(3);
  @$pb.TagNumber(4)
  set total($core.int value) => $_setSignedInt32(3, value);
  @$pb.TagNumber(4)
  $core.bool hasTotal() => $_has(3);
  @$pb.TagNumber(4)
  void clearTotal() => $_clearField(4);
}

class ConsultaRecurso extends $pb.GeneratedMessage {
  factory ConsultaRecurso({
    $core.String? recursoAudioId,
  }) {
    final result = ConsultaRecurso._();
    if (recursoAudioId != null) result.recursoAudioId = recursoAudioId;
    return result;
  }

  ConsultaRecurso._();

  factory ConsultaRecurso.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ConsultaRecurso()..mergeFromBuffer(data, registry);
  factory ConsultaRecurso.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ConsultaRecurso()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ConsultaRecurso',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'partyears.catalogo'),
      createEmptyInstance: ConsultaRecurso.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'recursoAudioId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ConsultaRecurso clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ConsultaRecurso copyWith(void Function(ConsultaRecurso) updates) =>
      super.copyWith((message) => updates(message as ConsultaRecurso))
          as ConsultaRecurso;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ConsultaRecurso() / ConsultaRecurso.new instead')
  static ConsultaRecurso create() => ConsultaRecurso._();
  static $pb.GeneratedMessage $_createMessage() => ConsultaRecurso._();
  @$core.override
  ConsultaRecurso createEmptyInstance() => ConsultaRecurso._();
  @$core.pragma('dart2js:noInline')
  static ConsultaRecurso getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ConsultaRecurso>(
          ConsultaRecurso.$_createMessage);
  static ConsultaRecurso? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get recursoAudioId => $_getSZ(0);
  @$pb.TagNumber(1)
  set recursoAudioId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRecursoAudioId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRecursoAudioId() => $_clearField(1);
}

class DetalleRecurso extends $pb.GeneratedMessage {
  factory DetalleRecurso({
    $core.String? recursoAudioId,
    $core.String? tipo,
    $core.bool? disponible,
    $fixnum.Int64? duracionMs,
    Cancion? cancion,
  }) {
    final result = DetalleRecurso._();
    if (recursoAudioId != null) result.recursoAudioId = recursoAudioId;
    if (tipo != null) result.tipo = tipo;
    if (disponible != null) result.disponible = disponible;
    if (duracionMs != null) result.duracionMs = duracionMs;
    if (cancion != null) result.cancion = cancion;
    return result;
  }

  DetalleRecurso._();

  factory DetalleRecurso.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DetalleRecurso()..mergeFromBuffer(data, registry);
  factory DetalleRecurso.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DetalleRecurso()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DetalleRecurso',
      package:
          const $pb.PackageName(_omitMessageNames ? '' : 'partyears.catalogo'),
      createEmptyInstance: DetalleRecurso.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'recursoAudioId')
    ..aOS(2, _omitFieldNames ? '' : 'tipo')
    ..aOB(3, _omitFieldNames ? '' : 'disponible')
    ..aInt64(4, _omitFieldNames ? '' : 'duracionMs')
    ..aOM<Cancion>(5, _omitFieldNames ? '' : 'cancion',
        subBuilder: Cancion.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DetalleRecurso clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DetalleRecurso copyWith(void Function(DetalleRecurso) updates) =>
      super.copyWith((message) => updates(message as DetalleRecurso))
          as DetalleRecurso;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use DetalleRecurso() / DetalleRecurso.new instead')
  static DetalleRecurso create() => DetalleRecurso._();
  static $pb.GeneratedMessage $_createMessage() => DetalleRecurso._();
  @$core.override
  DetalleRecurso createEmptyInstance() => DetalleRecurso._();
  @$core.pragma('dart2js:noInline')
  static DetalleRecurso getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<DetalleRecurso>(
          DetalleRecurso.$_createMessage);
  static DetalleRecurso? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get recursoAudioId => $_getSZ(0);
  @$pb.TagNumber(1)
  set recursoAudioId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRecursoAudioId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRecursoAudioId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get tipo => $_getSZ(1);
  @$pb.TagNumber(2)
  set tipo($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasTipo() => $_has(1);
  @$pb.TagNumber(2)
  void clearTipo() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.bool get disponible => $_getBF(2);
  @$pb.TagNumber(3)
  set disponible($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasDisponible() => $_has(2);
  @$pb.TagNumber(3)
  void clearDisponible() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get duracionMs => $_getI64(3);
  @$pb.TagNumber(4)
  set duracionMs($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasDuracionMs() => $_has(3);
  @$pb.TagNumber(4)
  void clearDuracionMs() => $_clearField(4);

  @$pb.TagNumber(5)
  Cancion get cancion => $_getN(4);
  @$pb.TagNumber(5)
  set cancion(Cancion value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasCancion() => $_has(4);
  @$pb.TagNumber(5)
  void clearCancion() => $_clearField(5);
  @$pb.TagNumber(5)
  Cancion ensureCancion() => $_ensure(4);
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
