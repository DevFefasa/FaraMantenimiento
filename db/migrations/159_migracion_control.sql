-- 159: control de migraciones aplicadas. Para verlas: SELECT * FROM migracion ORDER BY fiNumero DESC;
-- De la 160 en adelante, cada script termina con: CALL sp_migracion_registrar(160, '160_nombre');
-- Las anteriores se anotan con fdAplicada NULL (no se sabe cuándo se corrieron). 156, 157 y 158 solo si de verdad están en esta base.
-- Idempotente.
SET NAMES utf8mb4;

CREATE TABLE IF NOT EXISTS migracion (
  fiNumero INT NOT NULL,
  fcNombre VARCHAR(150) NOT NULL,
  fdAplicada DATETIME NULL COMMENT 'NULL = aplicada antes de existir este control',
  fiVeces INT NOT NULL DEFAULT 1 COMMENT 'cuántas veces se ha ejecutado',
  PRIMARY KEY (fiNumero)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

INSERT IGNORE INTO migracion (fiNumero, fcNombre) VALUES
  (1, '01_seguridad_tablas'),
  (2, '02_adjunto_tabla'),
  (3, '03_seguridad_datos'),
  (4, '04_sp_seguridad_login'),
  (5, '05_sp_seguridad_usuario'),
  (6, '06_sp_seguridad_rol_permiso'),
  (7, '07_sp_adjunto'),
  (8, '08_sp_seguridad_rol_guardar'),
  (9, '09_seguridad_indices_extra'),
  (10, '10_catalogos_tablas'),
  (11, '11_catalogos_datos'),
  (12, '12_ticket_tablas'),
  (13, '13_sp_catalogo_region_sucursal'),
  (14, '14_sp_catalogo_ubicacion_activo'),
  (15, '15_sp_catalogo_tipo_categoria_prioridad'),
  (16, '16_sp_catalogo_estado_motivoespera'),
  (17, '17_sp_catalogo_proveedor_tecnico'),
  (18, '18_sp_catalogo_parametro'),
  (19, '19_sp_catalogo_combos'),
  (20, '20_ticket_secuencia'),
  (21, '21_sp_ticket_crear'),
  (22, '22_sp_ticket_cambiar_estado'),
  (23, '23_sp_ticket_asignar_prioridad'),
  (24, '24_sp_ticket_ejecucion'),
  (25, '25_sp_ticket_material'),
  (26, '26_sp_ticket_encuesta_comentario'),
  (27, '27_sp_ticket_obtener'),
  (28, '28_sp_ticket_listar'),
  (29, '29_ticket_indices_extra'),
  (30, '30_sla_alerta_tabla'),
  (31, '31_sp_sla_revisar_vencimientos'),
  (32, '32_sp_ticket_cierre_automatico'),
  (33, '33_sp_sla_alertas_listar'),
  (40, '40_sp_reporte_resumen'),
  (41, '41_sp_reporte_tiempos'),
  (42, '42_sp_reporte_sla'),
  (43, '43_sp_reporte_tipo'),
  (44, '44_sp_reporte_mtbf'),
  (45, '45_sp_reporte_reincidencia'),
  (46, '46_sp_reporte_costos'),
  (47, '47_sp_reporte_productividad'),
  (48, '48_sp_reporte_satisfaccion'),
  (49, '49_sp_reporte_tendencia'),
  (50, '50_sp_reporte_activo_hojavida'),
  (51, '51_sp_reporte_mtbf_activo_id'),
  (52, '52_sp_reporte_costos_activo_id'),
  (55, '55_preventivo_tablas'),
  (56, '56_sp_preventivo_crud'),
  (57, '57_sp_preventivo_calendario'),
  (58, '58_sp_preventivo_generar'),
  (59, '59_sp_reporte_cumplimiento_preventivo'),
  (60, '60_sp_seguridad_permisos_usuario_rol'),
  (65, '65_encuesta_ciclo_dashboard_solicitante'),
  (66, '66_sp_ticket_cambiar_estado_lock'),
  (67, '67_sp_ticket_asignar_prioridad_lock'),
  (68, '68_sp_ticket_material_ejecucion_validaciones'),
  (69, '69_sla_listar_crear_json'),
  (70, '70_preventivo_calendario_color'),
  (75, '75_seguridad_debe_cambiar_correopendiente'),
  (76, '76_sp_seguridad_usuario_debe_cambiar'),
  (77, '77_sp_seguridad_rol_proteger'),
  (78, '78_sp_seguridad_pantalla_crud'),
  (79, '79_sp_seguridad_correo_pendiente'),
  (85, '85_correo_bandeja_columnas'),
  (86, '86_sp_correo'),
  (90, '90_usuario_active_directory'),
  (91, '91_ticket_sap_material_proveedor'),
  (92, '92_sp_ticket_asignar_sap_proveedor'),
  (93, '93_ticket_sin_recordatorio_sla'),
  (95, '95_area_departamento_tablas'),
  (96, '96_sp_catalogo_area_departamento'),
  (97, '97_usuario_ticket_area_departamento'),
  (98, '98_usuario_jefe_tecnico'),
  (99, '99_ticket_vistas'),
  (100, '100_ticket_ejecucion_historial'),
  (101, '101_ticket_detalle_area_departamento'),
  (102, '102_sucursales_reales'),
  (103, '103_ubicaciones_bodegas'),
  (104, '104_ubicaciones_activos_sucursales'),
  (105, '105_usuario_fk_sucursal'),
  (106, '106_montacargas_tablas'),
  (107, '107_sp_montacargas'),
  (108, '108_encuesta_cierra_ticket'),
  (109, '109_ticket_lista_fecha_cierre'),
  (110, '110_activo_inventario_codigo_auto'),
  (111, '111_sp_reporte_satisfaccion_comentarios'),
  (112, '112_sp_ticket_calendario'),
  (113, '113_codigo_auto_sucursal_ubicacion'),
  (114, '114_catalogos_medida_tiporesponsable'),
  (115, '115_reasignacion_historial_correo'),
  (116, '116_material_bodega_sap'),
  (117, '117_ticket_presupuesto'),
  (118, '118_presupuesto_aprobacion_escalonada'),
  (119, '119_presupuesto_nivel_admin_catalogo'),
  (120, '120_materiales_lote_precio_autoconsumo'),
  (122, '122_ticket_crear_ubicacion_tres_niveles'),
  (123, '123_catalogo_edificio_crud'),
  (124, '124_presupuesto_admin_sin_limite'),
  (125, '125_ticket_sin_prioridad_categoria'),
  (126, '126_preventivo_carga_anual'),
  (127, '127_preventivo_duracion_alcance_categorias'),
  (128, '128_sp_ticket_cambiar_categoria'),
  (130, '130_usuarios_mantenimiento_reunion'),
  (131, '131_sla_desde_creacion_reincidencia_categoria'),
  (132, '132_encuesta_cierre_automatico_conforme'),
  (133, '133_motivo_rechazo_programacion_categoria_contable'),
  (134, '134_reporte_costos_categoria_contable'),
  (135, '135_reporte_mensual_correo'),
  (136, '136_usuarios_mantenimiento_active_directory'),
  (137, '137_prioridad_tres_niveles_tecnicos_reales'),
  (138, '138_pantalla_dashboard_tiempos'),
  (139, '139_sp_reporte_dashboard_tiempos'),
  (140, '140_presupuesto_token_aprobacion'),
  (141, '141_ticket_compras_materiales'),
  (142, '142_adjunto_etapa_compra'),
  (143, '143_sp_ticket_obtener_compras'),
  (144, '144_presupuesto_anual_tabla'),
  (145, '145_sp_reporte_presupuesto_consumo'),
  (146, '146_sp_reporte_mensual_etapas'),
  (147, '147_sp_reporte_activo_hojavida_costo'),
  (148, '148_sp_reporte_ubicacion_hojavida'),
  (149, '149_pantalla_presupuesto_anual'),
  (150, '150_categorias_nombres_pedro'),
  (151, '151_rol_montacargas'),
  (152, '152_sp_preventivo_generar_sin_temporales'),
  (153, '153_montacargas_respuesta_si_no'),
  (154, '154_webauthn'),
  (155, '155_montacargas_solicitudes');

INSERT IGNORE INTO migracion (fiNumero, fcNombre) SELECT 156, '156_correo_modo' FROM DUAL
 WHERE EXISTS (SELECT 1 FROM information_schema.routines WHERE routine_schema = DATABASE() AND routine_name = 'sp_correo_configuracion_guardar');
INSERT IGNORE INTO migracion (fiNumero, fcNombre) SELECT 157, '157_montacargas_roles' FROM DUAL
 WHERE EXISTS (SELECT 1 FROM information_schema.routines WHERE routine_schema = DATABASE() AND routine_name = 'sp_montacargas_usuario_guardar');
INSERT IGNORE INTO migracion (fiNumero, fcNombre) SELECT 158, '158_montacargas_correos' FROM DUAL
 WHERE EXISTS (SELECT 1 FROM information_schema.routines WHERE routine_schema = DATABASE() AND routine_name = 'sp_correo_montacargas_datos');

DROP PROCEDURE IF EXISTS sp_migracion_registrar;

DELIMITER $$

CREATE PROCEDURE sp_migracion_registrar(IN p_fiNumero INT, IN p_fcNombre VARCHAR(150))
BEGIN
  INSERT INTO migracion (fiNumero, fcNombre, fdAplicada) VALUES (p_fiNumero, p_fcNombre, NOW())
  ON DUPLICATE KEY UPDATE fdAplicada = NOW(), fiVeces = fiVeces + 1;
  SELECT 200 AS fiCodigo, CONCAT('Migración registrada: ', p_fcNombre) AS fcMensaje, 1 AS fbSucces, NULL AS fjData;
END$$

DELIMITER ;

CALL sp_migracion_registrar(159, '159_migracion_control');
