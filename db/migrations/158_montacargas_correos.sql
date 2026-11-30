-- 158: datos para los correos de solicitudes de montacargas.
-- * sp_correo_montacargas_datos(p_fiSolicitudId): respuesta estándar + 2 result sets:
--     2.º la solicitud (una fila) con estado, prioridad, montacargas, sucursal, operador, registro y último cambio;
--     3.º destinatarios (fcGrupo, fcNombre, fcCorreo, fiUsuarioId): REVISOR, GERENTE y OPERADOR.
--   REVISOR  = usuarios activos con rol activo MONTACARGAS_REVISOR, de la sucursal del registro o sin sucursal.
--   GERENTE  = usuarios activos con rol activo MONTACARGAS_ADMIN.
--   OPERADOR = quien creó el registro (montacargasregistro.fiUsuarioId).
--   Solo usuarios activos con correo. El .NET elige el grupo, quita duplicados y al que hizo la acción.
-- Sin tablas temporales. Idempotente. Tablas: migraciones 106, 107 y 155.
-- Aplicar: docker exec -i MariaLocal sh -c 'mariadb -uroot -p"$MARIADB_ROOT_PASSWORD" faramantenimiento' < db/migrations/158_montacargas_correos.sql
SET NAMES utf8mb4;

DROP PROCEDURE IF EXISTS sp_correo_montacargas_datos;

DELIMITER $$

CREATE PROCEDURE sp_correo_montacargas_datos(IN p_fiSolicitudId INT)
proc: BEGIN
  DECLARE v_sucursal INT;
  DECLARE v_operador INT;

  SELECT r.fiSucursalId, r.fiUsuarioId INTO v_sucursal, v_operador
    FROM montacargassolicitud s
    JOIN montacargasregistro r ON r.fiId = s.fiRegistroId
   WHERE s.fiId = p_fiSolicitudId AND s.fbActivo = 1;

  IF v_operador IS NULL THEN
    SELECT 404 AS fiCodigo, 'La solicitud no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('solicitud', p_fiSolicitudId) AS fjData;

  -- 2.º: la solicitud
  SELECT s.fiId, s.fcNumero,
         e.fcCodigo AS fcEstadoCodigo, e.fcNombre AS fcEstadoNombre, e.fcColor AS fcEstadoColor,
         s.fcPrioridad, s.fcMotivo, s.fdCreado,
         m.fcNombre AS fcMontacargasNombre, m.fcCodigo AS fcMontacargasCodigo,
         su.fcNombre AS fcSucursalNombre,
         r.fiUsuarioId AS fiOperadorId, uo.fcNombre AS fcOperadorNombre,
         r.fiId AS fiRegistroId, r.fcTipo AS fcRegistroTipo, r.fdFecha AS fdFechaRegistro,
         r.fcResultado, r.fcPuedeOperar,
         b.fcComentario AS fcUltimoComentario,
         b.fiUsuarioId AS fiUltimoUsuarioId, ub.fcNombre AS fcUltimoUsuarioNombre, b.fdFecha AS fdUltimoCambio
    FROM montacargassolicitud s
    JOIN montacargasestado e ON e.fiId = s.fiEstadoId
    JOIN montacargasregistro r ON r.fiId = s.fiRegistroId
    JOIN montacargas m ON m.fiId = s.fiMontacargasId
    JOIN sucursal su ON su.fiId = r.fiSucursalId
    JOIN usuario uo ON uo.fiId = r.fiUsuarioId
    LEFT JOIN montacargassolicitudestado b
           ON b.fiId = (SELECT MAX(x.fiId) FROM montacargassolicitudestado x WHERE x.fiSolicitudId = s.fiId)
    LEFT JOIN usuario ub ON ub.fiId = b.fiUsuarioId
   WHERE s.fiId = p_fiSolicitudId;

  -- 3.º: destinatarios (usuarios y roles activos, con correo)
  SELECT 'REVISOR' AS fcGrupo, u.fcNombre AS fcNombre, TRIM(u.fcCorreo) AS fcCorreo, u.fiId AS fiUsuarioId
    FROM usuario u
    JOIN rol ro ON ro.fiId = u.fiRolId AND ro.fcCodigo = 'MONTACARGAS_REVISOR' AND ro.fbActivo = 1
   WHERE u.fbActivo = 1 AND TRIM(IFNULL(u.fcCorreo, '')) <> ''
     AND (u.fiSucursalId IS NULL OR u.fiSucursalId = v_sucursal)
  UNION ALL
  SELECT 'GERENTE', u.fcNombre, TRIM(u.fcCorreo), u.fiId
    FROM usuario u
    JOIN rol ro ON ro.fiId = u.fiRolId AND ro.fcCodigo = 'MONTACARGAS_ADMIN' AND ro.fbActivo = 1
   WHERE u.fbActivo = 1 AND TRIM(IFNULL(u.fcCorreo, '')) <> ''
  UNION ALL
  SELECT 'OPERADOR', u.fcNombre, TRIM(u.fcCorreo), u.fiId
    FROM usuario u
   WHERE u.fiId = v_operador AND u.fbActivo = 1 AND TRIM(IFNULL(u.fcCorreo, '')) <> '';
END$$

DELIMITER ;
