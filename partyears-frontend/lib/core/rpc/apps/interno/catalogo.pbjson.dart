// This is a generated file - do not edit.
//
// Generated from apps/interno/catalogo.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports
// ignore_for_file: unused_import

import 'dart:convert' as $convert;
import 'dart:core' as $core;
import 'dart:typed_data' as $typed_data;

@$core.Deprecated('Use busquedaDescriptor instead')
const Busqueda$json = {
  '1': 'Busqueda',
  '2': [
    {'1': 'q', '3': 1, '4': 1, '5': 9, '10': 'q'},
    {'1': 'pagina', '3': 2, '4': 1, '5': 5, '10': 'pagina'},
  ],
};

/// Descriptor for `Busqueda`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List busquedaDescriptor = $convert.base64Decode(
    'CghCdXNxdWVkYRIMCgFxGAEgASgJUgFxEhYKBnBhZ2luYRgCIAEoBVIGcGFnaW5h');

@$core.Deprecated('Use artistaDescriptor instead')
const Artista$json = {
  '1': 'Artista',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'nombre', '3': 2, '4': 1, '5': 9, '10': 'nombre'},
  ],
};

/// Descriptor for `Artista`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List artistaDescriptor = $convert.base64Decode(
    'CgdBcnRpc3RhEg4KAmlkGAEgASgJUgJpZBIWCgZub21icmUYAiABKAlSBm5vbWJyZQ==');

@$core.Deprecated('Use varianteDescriptor instead')
const Variante$json = {
  '1': 'Variante',
  '2': [
    {'1': 'recurso_audio_id', '3': 1, '4': 1, '5': 9, '10': 'recursoAudioId'},
    {'1': 'tipo', '3': 2, '4': 1, '5': 9, '10': 'tipo'},
    {'1': 'disponible', '3': 3, '4': 1, '5': 8, '10': 'disponible'},
  ],
};

/// Descriptor for `Variante`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List varianteDescriptor = $convert.base64Decode(
    'CghWYXJpYW50ZRIoChByZWN1cnNvX2F1ZGlvX2lkGAEgASgJUg5yZWN1cnNvQXVkaW9JZBISCg'
    'R0aXBvGAIgASgJUgR0aXBvEh4KCmRpc3BvbmlibGUYAyABKAhSCmRpc3BvbmlibGU=');

@$core.Deprecated('Use cancionDescriptor instead')
const Cancion$json = {
  '1': 'Cancion',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'titulo', '3': 2, '4': 1, '5': 9, '10': 'titulo'},
    {'1': 'duracion_ms', '3': 3, '4': 1, '5': 3, '10': 'duracionMs'},
    {
      '1': 'artistas',
      '3': 4,
      '4': 3,
      '5': 11,
      '6': '.partyears.catalogo.Artista',
      '10': 'artistas'
    },
    {
      '1': 'variantes',
      '3': 5,
      '4': 3,
      '5': 11,
      '6': '.partyears.catalogo.Variante',
      '10': 'variantes'
    },
  ],
};

/// Descriptor for `Cancion`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List cancionDescriptor = $convert.base64Decode(
    'CgdDYW5jaW9uEg4KAmlkGAEgASgJUgJpZBIWCgZ0aXR1bG8YAiABKAlSBnRpdHVsbxIfCgtkdX'
    'JhY2lvbl9tcxgDIAEoA1IKZHVyYWNpb25NcxI3CghhcnRpc3RhcxgEIAMoCzIbLnBhcnR5ZWFy'
    'cy5jYXRhbG9nby5BcnRpc3RhUghhcnRpc3RhcxI6Cgl2YXJpYW50ZXMYBSADKAsyHC5wYXJ0eW'
    'VhcnMuY2F0YWxvZ28uVmFyaWFudGVSCXZhcmlhbnRlcw==');

@$core.Deprecated('Use paginaCancionesDescriptor instead')
const PaginaCanciones$json = {
  '1': 'PaginaCanciones',
  '2': [
    {
      '1': 'resultados',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.partyears.catalogo.Cancion',
      '10': 'resultados'
    },
    {'1': 'pagina', '3': 2, '4': 1, '5': 5, '10': 'pagina'},
    {'1': 'total_paginas', '3': 3, '4': 1, '5': 5, '10': 'totalPaginas'},
    {'1': 'total', '3': 4, '4': 1, '5': 5, '10': 'total'},
  ],
};

/// Descriptor for `PaginaCanciones`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List paginaCancionesDescriptor = $convert.base64Decode(
    'Cg9QYWdpbmFDYW5jaW9uZXMSOwoKcmVzdWx0YWRvcxgBIAMoCzIbLnBhcnR5ZWFycy5jYXRhbG'
    '9nby5DYW5jaW9uUgpyZXN1bHRhZG9zEhYKBnBhZ2luYRgCIAEoBVIGcGFnaW5hEiMKDXRvdGFs'
    'X3BhZ2luYXMYAyABKAVSDHRvdGFsUGFnaW5hcxIUCgV0b3RhbBgEIAEoBVIFdG90YWw=');

@$core.Deprecated('Use consultaRecursoDescriptor instead')
const ConsultaRecurso$json = {
  '1': 'ConsultaRecurso',
  '2': [
    {'1': 'recurso_audio_id', '3': 1, '4': 1, '5': 9, '10': 'recursoAudioId'},
  ],
};

/// Descriptor for `ConsultaRecurso`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List consultaRecursoDescriptor = $convert.base64Decode(
    'Cg9Db25zdWx0YVJlY3Vyc28SKAoQcmVjdXJzb19hdWRpb19pZBgBIAEoCVIOcmVjdXJzb0F1ZG'
    'lvSWQ=');

@$core.Deprecated('Use detalleRecursoDescriptor instead')
const DetalleRecurso$json = {
  '1': 'DetalleRecurso',
  '2': [
    {'1': 'recurso_audio_id', '3': 1, '4': 1, '5': 9, '10': 'recursoAudioId'},
    {'1': 'tipo', '3': 2, '4': 1, '5': 9, '10': 'tipo'},
    {'1': 'disponible', '3': 3, '4': 1, '5': 8, '10': 'disponible'},
    {'1': 'duracion_ms', '3': 4, '4': 1, '5': 3, '10': 'duracionMs'},
    {
      '1': 'cancion',
      '3': 5,
      '4': 1,
      '5': 11,
      '6': '.partyears.catalogo.Cancion',
      '10': 'cancion'
    },
  ],
};

/// Descriptor for `DetalleRecurso`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List detalleRecursoDescriptor = $convert.base64Decode(
    'Cg5EZXRhbGxlUmVjdXJzbxIoChByZWN1cnNvX2F1ZGlvX2lkGAEgASgJUg5yZWN1cnNvQXVkaW'
    '9JZBISCgR0aXBvGAIgASgJUgR0aXBvEh4KCmRpc3BvbmlibGUYAyABKAhSCmRpc3BvbmlibGUS'
    'HwoLZHVyYWNpb25fbXMYBCABKANSCmR1cmFjaW9uTXMSNQoHY2FuY2lvbhgFIAEoCzIbLnBhcn'
    'R5ZWFycy5jYXRhbG9nby5DYW5jaW9uUgdjYW5jaW9u');
