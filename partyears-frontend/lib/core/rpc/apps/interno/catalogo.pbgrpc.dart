// This is a generated file - do not edit.
//
// Generated from apps/interno/catalogo.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:async' as $async;
import 'dart:core' as $core;

import 'package:grpc/service_api.dart' as $grpc;
import 'package:protobuf/protobuf.dart' as $pb;

import 'catalogo.pb.dart' as $0;

export 'catalogo.pb.dart';

@$pb.GrpcServiceName('partyears.catalogo.Catalogo')
class CatalogoClient extends $grpc.Client {
  /// The hostname for this service.
  static const $core.String defaultHost = '';

  /// OAuth scopes needed for the client.
  static const $core.List<$core.String> oauthScopes = [
    '',
  ];

  CatalogoClient(super.channel, {super.options, super.interceptors});

  /// Contrato 3.1.
  $grpc.ResponseFuture<$0.PaginaCanciones> buscarCanciones(
    $0.Busqueda request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$buscarCanciones, request, options: options);
  }

  /// Contrato 3.2.
  $grpc.ResponseFuture<$0.DetalleRecurso> consultarRecurso(
    $0.ConsultaRecurso request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$consultarRecurso, request, options: options);
  }

  // method descriptors

  static final _$buscarCanciones =
      $grpc.ClientMethod<$0.Busqueda, $0.PaginaCanciones>(
          '/partyears.catalogo.Catalogo/BuscarCanciones',
          ($0.Busqueda value) => value.writeToBuffer(),
          $0.PaginaCanciones.fromBuffer);
  static final _$consultarRecurso =
      $grpc.ClientMethod<$0.ConsultaRecurso, $0.DetalleRecurso>(
          '/partyears.catalogo.Catalogo/ConsultarRecurso',
          ($0.ConsultaRecurso value) => value.writeToBuffer(),
          $0.DetalleRecurso.fromBuffer);
}

@$pb.GrpcServiceName('partyears.catalogo.Catalogo')
abstract class CatalogoServiceBase extends $grpc.Service {
  $core.String get $name => 'partyears.catalogo.Catalogo';

  CatalogoServiceBase() {
    $addMethod($grpc.ServiceMethod<$0.Busqueda, $0.PaginaCanciones>(
        'BuscarCanciones',
        buscarCanciones_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.Busqueda.fromBuffer(value),
        ($0.PaginaCanciones value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.ConsultaRecurso, $0.DetalleRecurso>(
        'ConsultarRecurso',
        consultarRecurso_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.ConsultaRecurso.fromBuffer(value),
        ($0.DetalleRecurso value) => value.writeToBuffer()));
  }

  $async.Future<$0.PaginaCanciones> buscarCanciones_Pre(
      $grpc.ServiceCall $call, $async.Future<$0.Busqueda> $request) async {
    return buscarCanciones($call, await $request);
  }

  $async.Future<$0.PaginaCanciones> buscarCanciones(
      $grpc.ServiceCall call, $0.Busqueda request);

  $async.Future<$0.DetalleRecurso> consultarRecurso_Pre($grpc.ServiceCall $call,
      $async.Future<$0.ConsultaRecurso> $request) async {
    return consultarRecurso($call, await $request);
  }

  $async.Future<$0.DetalleRecurso> consultarRecurso(
      $grpc.ServiceCall call, $0.ConsultaRecurso request);
}
