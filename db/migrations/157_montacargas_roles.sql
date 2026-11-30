-- 157: Montacargas: gerente, encargados por sucursal y usuarios propios del módulo.
-- ===== FIRMAS (para los cursores; todos devuelven 1.er result set fiCodigo/fcMensaje/fbSucces/fjData) =====
-- p_fiUsuarioId SIEMPRE = usuario en sesión (actor); el alcance lo calcula el SP. Fuera de alcance = 404.
-- NUEVO   sp_montacargas_alcance(p_fiUsuarioId) -> 2.º: fcNivel('TODAS'|'SUCURSAL'|'PROPIOS'), fiSucursalId(NULL=todas),
--           fbPuedeRevisar, fbGestion, fbUsuarios, fbAutoAprobar. 401/403.
-- NUEVO   sp_montacargas_registro_acceso(p_fiRegistroId, p_fiUsuarioId) -> 200 | 404 (usar antes de servir fotos). fjData {montacargasregistro}.
-- CAMBIA  sp_montacargas_registro_listar(p_fdDesde, p_fdHasta, p_fiSucursalId, p_fiMontacargasId, p_fcTipo, p_fiUsuarioId)
--           p_fiUsuarioId antes era "filtro operador", ahora es el actor (pasar SIEMPRE). Columnas iguales a la 155.
-- CAMBIA  sp_montacargas_registro_obtener(p_fiId, p_fiUsuarioId) [nuevo param] -> 2.º registro (r.* + nombres), 3.º detalle. Igual a la 153.
-- CAMBIA  sp_montacargas_solicitud_listar(p_fiEstadoId, p_fiSucursalId, p_fiMontacargasId, p_fdDesde, p_fdHasta, p_fiUsuarioId)
--           p_fiUsuarioId = actor (pasar SIEMPRE). Columnas de la 155 + fiCreadoPor.
-- CAMBIA  sp_montacargas_solicitud_obtener(p_fiId, p_fiUsuarioId) [nuevo param] -> 2.º solicitud (+ fiCreadoPor), 3.º bitácora.
-- CAMBIA  sp_montacargas_solicitud_por_registro(p_fiRegistroId, p_fiUsuarioId) [nuevo param] -> 2.º solicitud (+ fiCreadoPor) o vacío.
-- CAMBIA  sp_montacargas_solicitud_estado(p_fiId, p_fcEstado, p_fcComentario, p_fiUsuarioId) [misma firma]
--           ahora valida MONTACARGAS_REVISION + sucursal en BD; 403 si aprueba (EN_REVISION) la propia salvo ADMIN/MONTACARGAS_ADMIN.
--           fjData {solicitud, estado}.
-- NUEVO   sp_montacargas_usuario_roles(p_fiUsuarioId) -> 2.º fiId, fcCodigo, fcNombre, fcDescripcion, fbActivo (solo MONTACARGAS y MONTACARGAS_REVISOR).
-- NUEVO   sp_montacargas_usuario_listar(p_fiUsuarioId) -> 2.º fiId, fcUsuario, fcActiveDirectory, fcNombre, fcCorreo, fcTelefono, fiRolId,
--           fcRolCodigo, fcRolNombre, fiSucursalId, fcSucursalNombre, fbEsLocal, fbDebeCambiarClave, fbActivo, fdUltimoAcceso,
--           fdCreado, fdModificado, fbTieneClave (nunca el hash). Mapea a UsuarioModelo.
-- NUEVO   sp_montacargas_usuario_obtener(p_fiId, p_fiUsuarioId) -> 2.º mismas columnas que listar. 404 si su rol no es del módulo.
-- NUEVO   sp_montacargas_usuario_guardar(p_fiId(0=nuevo), p_fcUsuario, p_fcActiveDirectory, p_fcNombre, p_fcCorreo, p_fcTelefono,
--           p_fiRolId, p_fiSucursalId(oblig.), p_fcClaveHash(oblig. al crear; ignorado al editar), p_fcIp, p_fiUsuarioId)
--           -> 201/200 fjData {usuario}; 409 "Ese usuario ya existe; pida al administrador que le asigne el rol". Nuevo: fbDebeCambiarClave=1.
-- NUEVO   sp_montacargas_usuario_activar(p_fiId, p_fbActivo, p_fcIp, p_fiUsuarioId) -> 200 fjData {usuario}.
-- NUEVO   sp_montacargas_usuario_clave(p_fiId, p_fcClaveHash, p_fcIp, p_fiUsuarioId) -> 200; deja fbDebeCambiarClave=1, fbEsLocal=1.
-- Bitácora (bitacoraacceso.fcAccion): MC_USUARIO_CREAR / _EDITAR / _ACTIVAR / _DESACTIVAR / _CLAVE.
-- ==========================================================================================================
-- * Roles: MONTACARGAS (operador, solo lo suyo), MONTACARGAS_REVISOR = "Encargado de montacargas" (su sucursal; sin sucursal = todas),
--   MONTACARGAS_ADMIN = "Gerente de montacargas" (todas las sucursales + equipos + usuarios del módulo). ADMIN: todo.
-- * Pantalla nueva MONTACARGAS_USUARIOS. Se quitan las pantallas de montacargas a MANTENIMIENTO, JEFATURA, GERENCIA y SOLICITANTE.
-- * Estado EN_REVISION se muestra como "Aprobada" (el código no cambia).
-- * El alcance se calcula SIEMPRE en el SP con el usuario en sesión (rol, permisos y sucursal vigentes en BD):
--     MONTACARGAS_GESTION                  -> todas las sucursales
--     MONTACARGAS_REVISION (sin GESTION)   -> la sucursal del usuario (si no tiene sucursal, todas)
--     solo MONTACARGAS                     -> solo sus propios registros
--   La sucursal que cuenta es la del registro (montacargasregistro.fiSucursalId). Fuera de alcance = 404 (no se revela si existe).
-- * Nadie aprueba (PENDIENTE -> EN_REVISION) su propia solicitud, salvo los roles ADMIN y MONTACARGAS_ADMIN.
-- * SP nuevos: sp_montacargas_alcance, sp_montacargas_registro_acceso, sp_montacargas_usuario_* (usuarios del módulo).
-- * SP recreados (cambia la firma: p_fiUsuarioId = usuario en sesión): registro_listar, registro_obtener, solicitud_listar,
--   solicitud_obtener, solicitud_por_registro, solicitud_estado.
-- Respuesta estándar fiCodigo/fcMensaje/fbSucces/fjData. Sin tablas temporales. Idempotente.
-- Aplicar: docker exec -i MariaLocal sh -c 'mariadb -uroot -p"$MARIADB_ROOT_PASSWORD" faramantenimiento' < db/migrations/157_montacargas_roles.sql
SET NAMES utf8mb4;

-- ================= Roles, pantallas y permisos =================

UPDATE rol SET fcNombre = 'Encargado de montacargas',
               fcDescripcion = 'Montacargas: registros y solicitudes de su sucursal (aprueba, manda a taller, resuelve o rechaza)',
               fdModificado = NOW()
 WHERE fcCodigo = 'MONTACARGAS_REVISOR' AND fcNombre <> 'Encargado de montacargas';

INSERT INTO rol (fcCodigo, fcNombre, fcDescripcion, fbActivo)
SELECT 'MONTACARGAS_ADMIN', 'Gerente de montacargas', 'Montacargas: todas las sucursales, equipos y usuarios del módulo', 1
FROM DUAL
WHERE NOT EXISTS (SELECT 1 FROM rol WHERE fcCodigo = 'MONTACARGAS_ADMIN');

INSERT IGNORE INTO pantalla (fcCodigo, fcNombre, fcDescripcion, fiOrden, fbActivo) VALUES
  ('MONTACARGAS_USUARIOS', 'Montacargas · usuarios', 'Crear y administrar operadores y encargados de montacargas', 63, 1);

UPDATE pantalla SET fcDescripcion = 'Ver registros y solicitudes de montacargas y cambiar su estado (encargado: su sucursal)', fdModificado = NOW()
 WHERE fcCodigo = 'MONTACARGAS_REVISION';

-- Gerente: las cuatro pantallas del módulo.
INSERT INTO rolpermiso (fiRolId, fiPantallaId)
SELECT r.fiId, p.fiId
FROM rol r
CROSS JOIN pantalla p
WHERE r.fcCodigo = 'MONTACARGAS_ADMIN'
  AND p.fcCodigo IN ('MONTACARGAS', 'MONTACARGAS_REVISION', 'MONTACARGAS_GESTION', 'MONTACARGAS_USUARIOS')
  AND NOT EXISTS (SELECT 1 FROM rolpermiso rp WHERE rp.fiRolId = r.fiId AND rp.fiPantallaId = p.fiId);

-- Encargado: MONTACARGAS y MONTACARGAS_REVISION (ya lo daba la 155; se asegura).
INSERT INTO rolpermiso (fiRolId, fiPantallaId)
SELECT r.fiId, p.fiId
FROM rol r
CROSS JOIN pantalla p
WHERE r.fcCodigo = 'MONTACARGAS_REVISOR' AND p.fcCodigo IN ('MONTACARGAS', 'MONTACARGAS_REVISION')
  AND NOT EXISTS (SELECT 1 FROM rolpermiso rp WHERE rp.fiRolId = r.fiId AND rp.fiPantallaId = p.fiId);

-- ADMIN: todas las del módulo.
INSERT INTO rolpermiso (fiRolId, fiPantallaId)
SELECT r.fiId, p.fiId
FROM rol r
CROSS JOIN pantalla p
WHERE r.fcCodigo = 'ADMIN'
  AND p.fcCodigo IN ('MONTACARGAS', 'MONTACARGAS_REVISION', 'MONTACARGAS_GESTION', 'MONTACARGAS_USUARIOS')
  AND NOT EXISTS (SELECT 1 FROM rolpermiso rp WHERE rp.fiRolId = r.fiId AND rp.fiPantallaId = p.fiId);

-- Mantenimiento, Jefatura, Gerencia y Solicitante ya no ven Montacargas.
DELETE rp FROM rolpermiso rp
JOIN rol r ON r.fiId = rp.fiRolId
JOIN pantalla p ON p.fiId = rp.fiPantallaId
WHERE r.fcCodigo IN ('MANTENIMIENTO', 'JEFATURA', 'GERENCIA', 'SOLICITANTE')
  AND p.fcCodigo IN ('MONTACARGAS', 'MONTACARGAS_GESTION', 'MONTACARGAS_REVISION', 'MONTACARGAS_USUARIOS');

-- El encargado/gerente "aprueba": EN_REVISION se muestra como "Aprobada".
UPDATE montacargasestado SET fcNombre = 'Aprobada', fdModificado = NOW()
 WHERE fcCodigo = 'EN_REVISION' AND fcNombre <> 'Aprobada';

-- ================= Procedimientos =================

DROP PROCEDURE IF EXISTS sp_montacargas_alcance;
DROP PROCEDURE IF EXISTS sp_montacargas_registro_acceso;
DROP PROCEDURE IF EXISTS sp_montacargas_registro_listar;
DROP PROCEDURE IF EXISTS sp_montacargas_registro_obtener;
DROP PROCEDURE IF EXISTS sp_montacargas_solicitud_listar;
DROP PROCEDURE IF EXISTS sp_montacargas_solicitud_obtener;
DROP PROCEDURE IF EXISTS sp_montacargas_solicitud_por_registro;
DROP PROCEDURE IF EXISTS sp_montacargas_solicitud_estado;
DROP PROCEDURE IF EXISTS sp_montacargas_usuario_roles;
DROP PROCEDURE IF EXISTS sp_montacargas_usuario_listar;
DROP PROCEDURE IF EXISTS sp_montacargas_usuario_obtener;
DROP PROCEDURE IF EXISTS sp_montacargas_usuario_guardar;
DROP PROCEDURE IF EXISTS sp_montacargas_usuario_activar;
DROP PROCEDURE IF EXISTS sp_montacargas_usuario_clave;

DELIMITER $$

-- Alcance del usuario en sesión (para que la pantalla arme filtros y botones; los SP lo vuelven a validar).
-- 2.º result set: fcNivel (TODAS, SUCURSAL, PROPIOS), fiSucursalId (sucursal del alcance o NULL = todas),
-- fbPuedeRevisar, fbGestion, fbUsuarios, fbAutoAprobar (puede aprobar sus propias solicitudes).
CREATE PROCEDURE sp_montacargas_alcance(IN p_fiUsuarioId INT)
proc: BEGIN
  DECLARE v_suc INT;
  DECLARE v_rol VARCHAR(30);
  DECLARE v_mc TINYINT;
  DECLARE v_rev TINYINT;
  DECLARE v_gest TINYINT;
  DECLARE v_usr TINYINT;

  SELECT u.fiSucursalId, r.fcCodigo,
         IFNULL(MAX(p.fcCodigo = 'MONTACARGAS'), 0), IFNULL(MAX(p.fcCodigo = 'MONTACARGAS_REVISION'), 0),
         IFNULL(MAX(p.fcCodigo = 'MONTACARGAS_GESTION'), 0), IFNULL(MAX(p.fcCodigo = 'MONTACARGAS_USUARIOS'), 0)
    INTO v_suc, v_rol, v_mc, v_rev, v_gest, v_usr
  FROM usuario u
  JOIN rol r ON r.fiId = u.fiRolId AND r.fbActivo = 1
  LEFT JOIN rolpermiso rp ON rp.fiRolId = r.fiId
  LEFT JOIN pantalla p ON p.fiId = rp.fiPantallaId AND p.fbActivo = 1
  WHERE u.fiId = p_fiUsuarioId AND u.fbActivo = 1
  GROUP BY u.fiId, u.fiSucursalId, r.fcCodigo;

  IF v_rol IS NULL THEN
    SELECT 401 AS fiCodigo, 'El usuario no es válido' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF v_mc = 0 AND v_rev = 0 AND v_gest = 0 AND v_usr = 0 AND v_rol <> 'ADMIN' THEN
    SELECT 403 AS fiCodigo, 'No tiene acceso al módulo de montacargas' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;
  SELECT CASE WHEN v_gest = 1 OR (v_rev = 1 AND v_suc IS NULL) THEN 'TODAS'
              WHEN v_rev = 1 THEN 'SUCURSAL' ELSE 'PROPIOS' END AS fcNivel,
         CASE WHEN v_gest = 0 AND v_rev = 1 THEN v_suc ELSE NULL END AS fiSucursalId,
         IF(v_rev = 1 OR v_gest = 1, 1, 0) AS fbPuedeRevisar,
         v_gest AS fbGestion,
         IF(v_usr = 1 OR v_rol = 'ADMIN', 1, 0) AS fbUsuarios,
         IF(v_rol IN ('ADMIN', 'MONTACARGAS_ADMIN'), 1, 0) AS fbAutoAprobar;
END$$

-- ¿El usuario en sesión puede ver este registro? 200 = sí; 404 = no existe o está fuera de su alcance. (Fotos del registro.)
CREATE PROCEDURE sp_montacargas_registro_acceso(IN p_fiRegistroId INT, IN p_fiUsuarioId INT)
proc: BEGIN
  DECLARE v_suc INT;
  DECLARE v_ok INT DEFAULT 0;
  DECLARE v_mc TINYINT;
  DECLARE v_rev TINYINT;
  DECLARE v_gest TINYINT;

  SELECT u.fiSucursalId,
         IFNULL(MAX(p.fcCodigo = 'MONTACARGAS'), 0), IFNULL(MAX(p.fcCodigo = 'MONTACARGAS_REVISION'), 0),
         IFNULL(MAX(p.fcCodigo = 'MONTACARGAS_GESTION'), 0)
    INTO v_suc, v_mc, v_rev, v_gest
  FROM usuario u
  JOIN rol r ON r.fiId = u.fiRolId AND r.fbActivo = 1
  LEFT JOIN rolpermiso rp ON rp.fiRolId = r.fiId
  LEFT JOIN pantalla p ON p.fiId = rp.fiPantallaId AND p.fbActivo = 1
  WHERE u.fiId = p_fiUsuarioId AND u.fbActivo = 1
  GROUP BY u.fiId, u.fiSucursalId;

  IF v_mc IS NULL THEN
    SELECT 401 AS fiCodigo, 'El usuario no es válido' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  SELECT COUNT(*) INTO v_ok
  FROM montacargasregistro x
  WHERE x.fiId = p_fiRegistroId
    AND (v_gest = 1
         OR (v_rev = 1 AND (v_suc IS NULL OR x.fiSucursalId = v_suc))
         OR (v_mc = 1 AND x.fiUsuarioId = p_fiUsuarioId));
  IF v_ok = 0 THEN
    SELECT 404 AS fiCodigo, 'El registro no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('montacargasregistro', p_fiRegistroId) AS fjData;
END$$

-- Registros dentro del alcance del usuario en sesión (p_fiUsuarioId). p_fiSucursalId es solo un filtro extra.
CREATE PROCEDURE sp_montacargas_registro_listar(
  IN p_fdDesde DATE, IN p_fdHasta DATE, IN p_fiSucursalId INT, IN p_fiMontacargasId INT,
  IN p_fcTipo VARCHAR(20), IN p_fiUsuarioId INT)
proc: BEGIN
  DECLARE v_suc INT;
  DECLARE v_mc TINYINT;
  DECLARE v_rev TINYINT;
  DECLARE v_gest TINYINT;

  SELECT u.fiSucursalId,
         IFNULL(MAX(p.fcCodigo = 'MONTACARGAS'), 0), IFNULL(MAX(p.fcCodigo = 'MONTACARGAS_REVISION'), 0),
         IFNULL(MAX(p.fcCodigo = 'MONTACARGAS_GESTION'), 0)
    INTO v_suc, v_mc, v_rev, v_gest
  FROM usuario u
  JOIN rol r ON r.fiId = u.fiRolId AND r.fbActivo = 1
  LEFT JOIN rolpermiso rp ON rp.fiRolId = r.fiId
  LEFT JOIN pantalla p ON p.fiId = rp.fiPantallaId AND p.fbActivo = 1
  WHERE u.fiId = p_fiUsuarioId AND u.fbActivo = 1
  GROUP BY u.fiId, u.fiSucursalId;

  IF v_mc IS NULL THEN
    SELECT 401 AS fiCodigo, 'El usuario no es válido' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF v_mc = 0 AND v_rev = 0 AND v_gest = 0 THEN
    SELECT 403 AS fiCodigo, 'No tiene permiso para ver los registros de montacargas' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;
  SELECT r.fiId, r.fdFecha, r.fcTipo, r.fcTurno, r.fnHorometro, r.fiMontacargasId,
         m.fcCodigo AS fcMontacargasCodigo, m.fcNombre AS fcMontacargasNombre,
         r.fiSucursalId, s.fcNombre AS fcSucursalNombre, r.fiUsuarioId, u.fcNombre AS fcUsuarioNombre,
         r.fcResultado, r.fcPuedeOperar, r.fbCondicionInsegura, r.fnLibrasGas,
         c.fcNombre AS fcCondicionNombre, d.fcNombre AS fcSucursalDestinoNombre,
         r.fiTicketId, t.fcNumero AS fcTicketNumero,
         (SELECT COUNT(*) FROM montacargasregistrodetalle x WHERE x.fiRegistroId = r.fiId AND x.fcValor = 'MALO') AS fiMalos,
         so.fiId AS fiSolicitudId, so.fcNumero AS fcSolicitudNumero,
         se.fcNombre AS fcSolicitudEstado, se.fcColor AS fcSolicitudColor
  FROM montacargasregistro r
  JOIN montacargas m ON m.fiId = r.fiMontacargasId
  JOIN sucursal s ON s.fiId = r.fiSucursalId
  JOIN usuario u ON u.fiId = r.fiUsuarioId
  LEFT JOIN montacargasopcion c ON c.fiId = r.fiCondicionId
  LEFT JOIN sucursal d ON d.fiId = r.fiSucursalDestinoId
  LEFT JOIN ticket t ON t.fiId = r.fiTicketId
  LEFT JOIN montacargassolicitud so ON so.fiRegistroId = r.fiId AND so.fbActivo = 1
  LEFT JOIN montacargasestado se ON se.fiId = so.fiEstadoId
  WHERE (v_gest = 1
         OR (v_rev = 1 AND (v_suc IS NULL OR r.fiSucursalId = v_suc))
         OR (v_mc = 1 AND r.fiUsuarioId = p_fiUsuarioId))
    AND (p_fdDesde IS NULL OR r.fdFecha >= p_fdDesde)
    AND (p_fdHasta IS NULL OR r.fdFecha < p_fdHasta + INTERVAL 1 DAY)
    AND (IFNULL(p_fiSucursalId,0) <= 0 OR r.fiSucursalId = p_fiSucursalId)
    AND (IFNULL(p_fiMontacargasId,0) <= 0 OR r.fiMontacargasId = p_fiMontacargasId)
    AND (TRIM(IFNULL(p_fcTipo,'')) = '' OR r.fcTipo = p_fcTipo)
  ORDER BY r.fdFecha DESC, r.fiId DESC
  LIMIT 2000;
END$$

-- Igual que la 153 + alcance del usuario en sesión (fuera de alcance = 404).
CREATE PROCEDURE sp_montacargas_registro_obtener(IN p_fiId INT, IN p_fiUsuarioId INT)
proc: BEGIN
  DECLARE v_suc INT;
  DECLARE v_ok INT DEFAULT 0;
  DECLARE v_mc TINYINT;
  DECLARE v_rev TINYINT;
  DECLARE v_gest TINYINT;

  SELECT u.fiSucursalId,
         IFNULL(MAX(p.fcCodigo = 'MONTACARGAS'), 0), IFNULL(MAX(p.fcCodigo = 'MONTACARGAS_REVISION'), 0),
         IFNULL(MAX(p.fcCodigo = 'MONTACARGAS_GESTION'), 0)
    INTO v_suc, v_mc, v_rev, v_gest
  FROM usuario u
  JOIN rol r ON r.fiId = u.fiRolId AND r.fbActivo = 1
  LEFT JOIN rolpermiso rp ON rp.fiRolId = r.fiId
  LEFT JOIN pantalla p ON p.fiId = rp.fiPantallaId AND p.fbActivo = 1
  WHERE u.fiId = p_fiUsuarioId AND u.fbActivo = 1
  GROUP BY u.fiId, u.fiSucursalId;

  IF v_mc IS NULL THEN
    SELECT 401 AS fiCodigo, 'El usuario no es válido' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  SELECT COUNT(*) INTO v_ok
  FROM montacargasregistro x
  WHERE x.fiId = p_fiId
    AND (v_gest = 1
         OR (v_rev = 1 AND (v_suc IS NULL OR x.fiSucursalId = v_suc))
         OR (v_mc = 1 AND x.fiUsuarioId = p_fiUsuarioId));
  IF v_ok = 0 THEN
    SELECT 404 AS fiCodigo, 'El registro no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;
  SELECT r.*, m.fcCodigo AS fcMontacargasCodigo, m.fcNombre AS fcMontacargasNombre,
         s.fcNombre AS fcSucursalNombre, ub.fcNombre AS fcUbicacionNombre, u.fcNombre AS fcUsuarioNombre,
         mt.fcNombre AS fcMotivoTrasladoNombre, c.fcNombre AS fcCondicionNombre, c.fcCodigo AS fcCondicionCodigo,
         so.fcNombre AS fcSucursalOrigenNombre, sd.fcNombre AS fcSucursalDestinoNombre, t.fcNumero AS fcTicketNumero
  FROM montacargasregistro r
  JOIN montacargas m ON m.fiId = r.fiMontacargasId
  JOIN sucursal s ON s.fiId = r.fiSucursalId
  LEFT JOIN ubicacion ub ON ub.fiId = r.fiUbicacionId
  JOIN usuario u ON u.fiId = r.fiUsuarioId
  LEFT JOIN montacargasopcion mt ON mt.fiId = r.fiMotivoTrasladoId
  LEFT JOIN montacargasopcion c ON c.fiId = r.fiCondicionId
  LEFT JOIN sucursal so ON so.fiId = r.fiSucursalOrigenId
  LEFT JOIN sucursal sd ON sd.fiId = r.fiSucursalDestinoId
  LEFT JOIN ticket t ON t.fiId = r.fiTicketId
  WHERE r.fiId = p_fiId;
  SELECT d.fiOpcionId, o.fcGrupo, o.fcCodigo, o.fcNombre, o.fcRespuesta, o.fiOrden, d.fcValor
  FROM montacargasregistrodetalle d
  JOIN montacargasopcion o ON o.fiId = d.fiOpcionId
  WHERE d.fiRegistroId = p_fiId
  ORDER BY o.fcGrupo, o.fiOrden;
END$$

-- Solicitudes dentro del alcance del usuario en sesión. p_fiSucursalId es solo un filtro extra.
CREATE PROCEDURE sp_montacargas_solicitud_listar(
  IN p_fiEstadoId INT, IN p_fiSucursalId INT, IN p_fiMontacargasId INT,
  IN p_fdDesde DATE, IN p_fdHasta DATE, IN p_fiUsuarioId INT)
proc: BEGIN
  DECLARE v_suc INT;
  DECLARE v_mc TINYINT;
  DECLARE v_rev TINYINT;
  DECLARE v_gest TINYINT;

  SELECT u.fiSucursalId,
         IFNULL(MAX(p.fcCodigo = 'MONTACARGAS'), 0), IFNULL(MAX(p.fcCodigo = 'MONTACARGAS_REVISION'), 0),
         IFNULL(MAX(p.fcCodigo = 'MONTACARGAS_GESTION'), 0)
    INTO v_suc, v_mc, v_rev, v_gest
  FROM usuario u
  JOIN rol r ON r.fiId = u.fiRolId AND r.fbActivo = 1
  LEFT JOIN rolpermiso rp ON rp.fiRolId = r.fiId
  LEFT JOIN pantalla p ON p.fiId = rp.fiPantallaId AND p.fbActivo = 1
  WHERE u.fiId = p_fiUsuarioId AND u.fbActivo = 1
  GROUP BY u.fiId, u.fiSucursalId;

  IF v_mc IS NULL THEN
    SELECT 401 AS fiCodigo, 'El usuario no es válido' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF v_mc = 0 AND v_rev = 0 AND v_gest = 0 THEN
    SELECT 403 AS fiCodigo, 'No tiene permiso para ver las solicitudes de montacargas' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;
  SELECT s.fiId, s.fcNumero, s.fiRegistroId, s.fiMontacargasId,
         m.fcCodigo AS fcMontacargasCodigo, m.fcNombre AS fcMontacargasNombre,
         r.fiSucursalId, su.fcNombre AS fcSucursalNombre,
         r.fcTipo, r.fdFecha AS fdFechaRegistro, r.fiUsuarioId AS fiOperadorId, uo.fcNombre AS fcOperadorNombre,
         s.fcPrioridad, s.fcMotivo, s.fiEstadoId, e.fcCodigo AS fcEstadoCodigo, e.fcNombre AS fcEstadoNombre,
         e.fcColor AS fcEstadoColor, e.fbFinal AS fbEstadoFinal,
         s.fdCreado, s.fiCreadoPor, s.fiRevisadoPor, ur.fcNombre AS fcRevisadoPorNombre, s.fdRevisado
  FROM montacargassolicitud s
  JOIN montacargasestado e ON e.fiId = s.fiEstadoId
  JOIN montacargasregistro r ON r.fiId = s.fiRegistroId
  JOIN montacargas m ON m.fiId = s.fiMontacargasId
  JOIN sucursal su ON su.fiId = r.fiSucursalId
  JOIN usuario uo ON uo.fiId = r.fiUsuarioId
  LEFT JOIN usuario ur ON ur.fiId = s.fiRevisadoPor
  WHERE s.fbActivo = 1
    AND (v_gest = 1
         OR (v_rev = 1 AND (v_suc IS NULL OR r.fiSucursalId = v_suc))
         OR (v_mc = 1 AND r.fiUsuarioId = p_fiUsuarioId))
    AND (IFNULL(p_fiEstadoId, 0) <= 0 OR s.fiEstadoId = p_fiEstadoId)
    AND (IFNULL(p_fiSucursalId, 0) <= 0 OR r.fiSucursalId = p_fiSucursalId)
    AND (IFNULL(p_fiMontacargasId, 0) <= 0 OR s.fiMontacargasId = p_fiMontacargasId)
    AND (p_fdDesde IS NULL OR s.fdCreado >= p_fdDesde)
    AND (p_fdHasta IS NULL OR s.fdCreado < p_fdHasta + INTERVAL 1 DAY)
  ORDER BY s.fdCreado DESC, s.fiId DESC
  LIMIT 2000;
END$$

-- 2.º result set: la solicitud (una fila). 3.º: bitácora de estados. Fuera de alcance = 404.
CREATE PROCEDURE sp_montacargas_solicitud_obtener(IN p_fiId INT, IN p_fiUsuarioId INT)
proc: BEGIN
  DECLARE v_suc INT;
  DECLARE v_ok INT DEFAULT 0;
  DECLARE v_mc TINYINT;
  DECLARE v_rev TINYINT;
  DECLARE v_gest TINYINT;

  SELECT u.fiSucursalId,
         IFNULL(MAX(p.fcCodigo = 'MONTACARGAS'), 0), IFNULL(MAX(p.fcCodigo = 'MONTACARGAS_REVISION'), 0),
         IFNULL(MAX(p.fcCodigo = 'MONTACARGAS_GESTION'), 0)
    INTO v_suc, v_mc, v_rev, v_gest
  FROM usuario u
  JOIN rol r ON r.fiId = u.fiRolId AND r.fbActivo = 1
  LEFT JOIN rolpermiso rp ON rp.fiRolId = r.fiId
  LEFT JOIN pantalla p ON p.fiId = rp.fiPantallaId AND p.fbActivo = 1
  WHERE u.fiId = p_fiUsuarioId AND u.fbActivo = 1
  GROUP BY u.fiId, u.fiSucursalId;

  IF v_mc IS NULL THEN
    SELECT 401 AS fiCodigo, 'El usuario no es válido' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  SELECT COUNT(*) INTO v_ok
  FROM montacargassolicitud s
  JOIN montacargasregistro r ON r.fiId = s.fiRegistroId
  WHERE s.fiId = p_fiId AND s.fbActivo = 1
    AND (v_gest = 1
         OR (v_rev = 1 AND (v_suc IS NULL OR r.fiSucursalId = v_suc))
         OR (v_mc = 1 AND r.fiUsuarioId = p_fiUsuarioId));
  IF v_ok = 0 THEN
    SELECT 404 AS fiCodigo, 'La solicitud no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;
  SELECT s.fiId, s.fcNumero, s.fiRegistroId, s.fiMontacargasId,
         m.fcCodigo AS fcMontacargasCodigo, m.fcNombre AS fcMontacargasNombre,
         r.fiSucursalId, su.fcNombre AS fcSucursalNombre,
         r.fcTipo, r.fdFecha AS fdFechaRegistro, r.fiUsuarioId AS fiOperadorId, uo.fcNombre AS fcOperadorNombre,
         s.fcPrioridad, s.fcMotivo, s.fiEstadoId, e.fcCodigo AS fcEstadoCodigo, e.fcNombre AS fcEstadoNombre,
         e.fcColor AS fcEstadoColor, e.fbFinal AS fbEstadoFinal,
         s.fdCreado, s.fiCreadoPor, s.fiRevisadoPor, ur.fcNombre AS fcRevisadoPorNombre, s.fdRevisado
  FROM montacargassolicitud s
  JOIN montacargasestado e ON e.fiId = s.fiEstadoId
  JOIN montacargasregistro r ON r.fiId = s.fiRegistroId
  JOIN montacargas m ON m.fiId = s.fiMontacargasId
  JOIN sucursal su ON su.fiId = r.fiSucursalId
  JOIN usuario uo ON uo.fiId = r.fiUsuarioId
  LEFT JOIN usuario ur ON ur.fiId = s.fiRevisadoPor
  WHERE s.fiId = p_fiId;
  SELECT b.fiId, b.fiEstadoAnteriorId, ea.fcNombre AS fcEstadoAnteriorNombre,
         b.fiEstadoId, en.fcNombre AS fcEstadoNombre, en.fcColor AS fcEstadoColor,
         b.fcComentario, b.fiUsuarioId, u.fcNombre AS fcUsuarioNombre, b.fdFecha
  FROM montacargassolicitudestado b
  JOIN montacargasestado en ON en.fiId = b.fiEstadoId
  LEFT JOIN montacargasestado ea ON ea.fiId = b.fiEstadoAnteriorId
  LEFT JOIN usuario u ON u.fiId = b.fiUsuarioId
  WHERE b.fiSolicitudId = p_fiId
  ORDER BY b.fdFecha DESC, b.fiId DESC;
END$$

-- Solicitud de un registro (el 2.º result set puede venir vacío). Registro fuera de alcance = 404.
CREATE PROCEDURE sp_montacargas_solicitud_por_registro(IN p_fiRegistroId INT, IN p_fiUsuarioId INT)
proc: BEGIN
  DECLARE v_suc INT;
  DECLARE v_ok INT DEFAULT 0;
  DECLARE v_mc TINYINT;
  DECLARE v_rev TINYINT;
  DECLARE v_gest TINYINT;

  SELECT u.fiSucursalId,
         IFNULL(MAX(p.fcCodigo = 'MONTACARGAS'), 0), IFNULL(MAX(p.fcCodigo = 'MONTACARGAS_REVISION'), 0),
         IFNULL(MAX(p.fcCodigo = 'MONTACARGAS_GESTION'), 0)
    INTO v_suc, v_mc, v_rev, v_gest
  FROM usuario u
  JOIN rol r ON r.fiId = u.fiRolId AND r.fbActivo = 1
  LEFT JOIN rolpermiso rp ON rp.fiRolId = r.fiId
  LEFT JOIN pantalla p ON p.fiId = rp.fiPantallaId AND p.fbActivo = 1
  WHERE u.fiId = p_fiUsuarioId AND u.fbActivo = 1
  GROUP BY u.fiId, u.fiSucursalId;

  IF v_mc IS NULL THEN
    SELECT 401 AS fiCodigo, 'El usuario no es válido' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  SELECT COUNT(*) INTO v_ok
  FROM montacargasregistro x
  WHERE x.fiId = p_fiRegistroId
    AND (v_gest = 1
         OR (v_rev = 1 AND (v_suc IS NULL OR x.fiSucursalId = v_suc))
         OR (v_mc = 1 AND x.fiUsuarioId = p_fiUsuarioId));
  IF v_ok = 0 THEN
    SELECT 404 AS fiCodigo, 'El registro no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;
  SELECT s.fiId, s.fcNumero, s.fiRegistroId, s.fiMontacargasId,
         m.fcCodigo AS fcMontacargasCodigo, m.fcNombre AS fcMontacargasNombre,
         r.fiSucursalId, su.fcNombre AS fcSucursalNombre,
         r.fcTipo, r.fdFecha AS fdFechaRegistro, r.fiUsuarioId AS fiOperadorId, uo.fcNombre AS fcOperadorNombre,
         s.fcPrioridad, s.fcMotivo, s.fiEstadoId, e.fcCodigo AS fcEstadoCodigo, e.fcNombre AS fcEstadoNombre,
         e.fcColor AS fcEstadoColor, e.fbFinal AS fbEstadoFinal,
         s.fdCreado, s.fiCreadoPor, s.fiRevisadoPor, ur.fcNombre AS fcRevisadoPorNombre, s.fdRevisado
  FROM montacargassolicitud s
  JOIN montacargasestado e ON e.fiId = s.fiEstadoId
  JOIN montacargasregistro r ON r.fiId = s.fiRegistroId
  JOIN montacargas m ON m.fiId = s.fiMontacargasId
  JOIN sucursal su ON su.fiId = r.fiSucursalId
  JOIN usuario uo ON uo.fiId = r.fiUsuarioId
  LEFT JOIN usuario ur ON ur.fiId = s.fiRevisadoPor
  WHERE s.fiRegistroId = p_fiRegistroId AND s.fbActivo = 1;
END$$

-- Cambia el estado. Transiciones (sin cambios): PENDIENTE→EN_REVISION(aprobada)|RECHAZADA; EN_REVISION→EN_TALLER|RESUELTA|RECHAZADA;
-- EN_TALLER→RESUELTA. Comentario obligatorio en RESUELTA y RECHAZADA.
-- Permiso: MONTACARGAS_REVISION; alcance: GESTION = todas, si no la sucursal del usuario (sin sucursal = todas). Fuera de alcance = 404.
-- Nadie aprueba su propia solicitud (operador del registro o quien la creó), salvo ADMIN y MONTACARGAS_ADMIN.
CREATE PROCEDURE sp_montacargas_solicitud_estado(
  IN p_fiId INT, IN p_fcEstado VARCHAR(20), IN p_fcComentario VARCHAR(500), IN p_fiUsuarioId INT)
proc: BEGIN
  DECLARE v_actualId INT;
  DECLARE v_actual VARCHAR(20);
  DECLARE v_actualNombre VARCHAR(60);
  DECLARE v_nuevoId INT;
  DECLARE v_nuevoNombre VARCHAR(60);
  DECLARE v_nuevo VARCHAR(20);
  DECLARE v_com VARCHAR(500);
  DECLARE v_ok TINYINT DEFAULT 0;
  DECLARE v_suc INT;
  DECLARE v_rol VARCHAR(30);
  DECLARE v_rev TINYINT;
  DECLARE v_gest TINYINT;
  DECLARE v_regSuc INT;
  DECLARE v_operador INT;
  DECLARE v_creador INT;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SELECT 500 AS fiCodigo, 'Ocurrió un error al cambiar el estado de la solicitud' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
  END;

  SET v_nuevo = UPPER(TRIM(IFNULL(p_fcEstado, '')));
  SET v_com = NULLIF(TRIM(IFNULL(p_fcComentario, '')), '');

  SELECT u.fiSucursalId, r.fcCodigo,
         IFNULL(MAX(p.fcCodigo = 'MONTACARGAS_REVISION'), 0), IFNULL(MAX(p.fcCodigo = 'MONTACARGAS_GESTION'), 0)
    INTO v_suc, v_rol, v_rev, v_gest
  FROM usuario u
  JOIN rol r ON r.fiId = u.fiRolId AND r.fbActivo = 1
  LEFT JOIN rolpermiso rp ON rp.fiRolId = r.fiId
  LEFT JOIN pantalla p ON p.fiId = rp.fiPantallaId AND p.fbActivo = 1
  WHERE u.fiId = p_fiUsuarioId AND u.fbActivo = 1
  GROUP BY u.fiId, u.fiSucursalId, r.fcCodigo;

  IF v_rol IS NULL THEN
    SELECT 401 AS fiCodigo, 'El usuario no es válido' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF v_rev = 0 THEN
    SELECT 403 AS fiCodigo, 'No tiene permiso para cambiar el estado de las solicitudes' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  SELECT fiId, fcNombre INTO v_nuevoId, v_nuevoNombre FROM montacargasestado WHERE fcCodigo = v_nuevo AND fbActivo = 1;
  IF v_nuevoId IS NULL THEN
    SELECT 400 AS fiCodigo, 'El estado no es válido' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF v_nuevo IN ('RESUELTA', 'RECHAZADA') AND v_com IS NULL THEN
    SELECT 400 AS fiCodigo, 'El comentario es obligatorio al resolver o rechazar la solicitud' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  START TRANSACTION;

  SELECT s.fiEstadoId, s.fiCreadoPor INTO v_actualId, v_creador
  FROM montacargassolicitud s WHERE s.fiId = p_fiId AND s.fbActivo = 1 FOR UPDATE;
  IF v_actualId IS NOT NULL THEN
    SELECT fiSucursalId, fiUsuarioId INTO v_regSuc, v_operador
    FROM montacargasregistro WHERE fiId = (SELECT fiRegistroId FROM montacargassolicitud WHERE fiId = p_fiId);
  END IF;
  IF v_actualId IS NULL OR (v_gest = 0 AND v_suc IS NOT NULL AND v_regSuc <> v_suc) THEN
    ROLLBACK;
    SELECT 404 AS fiCodigo, 'La solicitud no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  SELECT fcCodigo, fcNombre INTO v_actual, v_actualNombre FROM montacargasestado WHERE fiId = v_actualId;

  SET v_ok = CASE
    WHEN v_actual = 'PENDIENTE' AND v_nuevo IN ('EN_REVISION', 'RECHAZADA') THEN 1
    WHEN v_actual = 'EN_REVISION' AND v_nuevo IN ('EN_TALLER', 'RESUELTA', 'RECHAZADA') THEN 1
    WHEN v_actual = 'EN_TALLER' AND v_nuevo = 'RESUELTA' THEN 1
    ELSE 0 END;
  IF v_ok = 0 THEN
    ROLLBACK;
    SELECT 409 AS fiCodigo, CONCAT('No se puede pasar la solicitud de "', v_actualNombre, '" a "', v_nuevoNombre, '"') AS fcMensaje,
           0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  IF v_nuevo = 'EN_REVISION' AND v_rol NOT IN ('ADMIN', 'MONTACARGAS_ADMIN')
     AND (v_operador = p_fiUsuarioId OR IFNULL(v_creador, 0) = p_fiUsuarioId) THEN
    ROLLBACK;
    SELECT 403 AS fiCodigo, 'No puede aprobar su propia solicitud; debe aprobarla otro encargado o el gerente' AS fcMensaje,
           0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  UPDATE montacargassolicitud
     SET fiEstadoId = v_nuevoId, fiRevisadoPor = p_fiUsuarioId, fdRevisado = NOW(),
         fdModificado = NOW(), fiModificadoPor = p_fiUsuarioId
   WHERE fiId = p_fiId;
  INSERT INTO montacargassolicitudestado (fiSolicitudId, fiEstadoAnteriorId, fiEstadoId, fcComentario, fiUsuarioId)
  VALUES (p_fiId, v_actualId, v_nuevoId, v_com, p_fiUsuarioId);

  COMMIT;
  SELECT 200 AS fiCodigo, CONCAT('Solicitud en estado: ', v_nuevoNombre) AS fcMensaje, 1 AS fbSucces,
         JSON_OBJECT('solicitud', p_fiId, 'estado', v_nuevo) AS fjData;
END$$

-- ================= Usuarios del módulo (pantalla MONTACARGAS_USUARIOS) =================
-- Solo usuarios cuyo rol ACTUAL sea MONTACARGAS o MONTACARGAS_REVISOR, y solo se asignan esos dos roles.
-- El actor debe tener MONTACARGAS_USUARIOS (rolpermiso vigente) o ser ADMIN. Nunca se devuelve el hash.

-- Roles que se pueden asignar desde el módulo.
CREATE PROCEDURE sp_montacargas_usuario_roles(IN p_fiUsuarioId INT)
proc: BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM usuario u
    JOIN rol r ON r.fiId = u.fiRolId AND r.fbActivo = 1
    WHERE u.fiId = p_fiUsuarioId AND u.fbActivo = 1
      AND (r.fcCodigo = 'ADMIN' OR EXISTS (
            SELECT 1 FROM rolpermiso rp JOIN pantalla p ON p.fiId = rp.fiPantallaId AND p.fbActivo = 1
            WHERE rp.fiRolId = r.fiId AND p.fcCodigo = 'MONTACARGAS_USUARIOS'))) THEN
    SELECT 403 AS fiCodigo, 'No tiene permiso para administrar usuarios de montacargas' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;
  SELECT fiId, fcCodigo, fcNombre, fcDescripcion, fbActivo
  FROM rol
  WHERE fcCodigo IN ('MONTACARGAS', 'MONTACARGAS_REVISOR') AND fbActivo = 1
  ORDER BY FIELD(fcCodigo, 'MONTACARGAS', 'MONTACARGAS_REVISOR');
END$$

CREATE PROCEDURE sp_montacargas_usuario_listar(IN p_fiUsuarioId INT)
proc: BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM usuario u
    JOIN rol r ON r.fiId = u.fiRolId AND r.fbActivo = 1
    WHERE u.fiId = p_fiUsuarioId AND u.fbActivo = 1
      AND (r.fcCodigo = 'ADMIN' OR EXISTS (
            SELECT 1 FROM rolpermiso rp JOIN pantalla p ON p.fiId = rp.fiPantallaId AND p.fbActivo = 1
            WHERE rp.fiRolId = r.fiId AND p.fcCodigo = 'MONTACARGAS_USUARIOS'))) THEN
    SELECT 403 AS fiCodigo, 'No tiene permiso para administrar usuarios de montacargas' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;
  SELECT u.fiId, u.fcUsuario, u.fcActiveDirectory, u.fcNombre, u.fcCorreo, u.fcTelefono,
         u.fiRolId, r.fcCodigo AS fcRolCodigo, r.fcNombre AS fcRolNombre,
         u.fiSucursalId, s.fcNombre AS fcSucursalNombre,
         u.fbEsLocal, u.fbDebeCambiarClave, u.fbActivo, u.fdUltimoAcceso, u.fdCreado, u.fdModificado,
         IF(u.fcClaveHash IS NULL OR u.fcClaveHash = '', 0, 1) AS fbTieneClave
  FROM usuario u
  JOIN rol r ON r.fiId = u.fiRolId
  LEFT JOIN sucursal s ON s.fiId = u.fiSucursalId
  WHERE r.fcCodigo IN ('MONTACARGAS', 'MONTACARGAS_REVISOR')
  ORDER BY u.fbActivo DESC, u.fcNombre;
END$$

CREATE PROCEDURE sp_montacargas_usuario_obtener(IN p_fiId INT, IN p_fiUsuarioId INT)
proc: BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM usuario u
    JOIN rol r ON r.fiId = u.fiRolId AND r.fbActivo = 1
    WHERE u.fiId = p_fiUsuarioId AND u.fbActivo = 1
      AND (r.fcCodigo = 'ADMIN' OR EXISTS (
            SELECT 1 FROM rolpermiso rp JOIN pantalla p ON p.fiId = rp.fiPantallaId AND p.fbActivo = 1
            WHERE rp.fiRolId = r.fiId AND p.fcCodigo = 'MONTACARGAS_USUARIOS'))) THEN
    SELECT 403 AS fiCodigo, 'No tiene permiso para administrar usuarios de montacargas' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM usuario u JOIN rol r ON r.fiId = u.fiRolId
                 WHERE u.fiId = p_fiId AND r.fcCodigo IN ('MONTACARGAS', 'MONTACARGAS_REVISOR')) THEN
    SELECT 404 AS fiCodigo, 'El usuario no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;
  SELECT u.fiId, u.fcUsuario, u.fcActiveDirectory, u.fcNombre, u.fcCorreo, u.fcTelefono,
         u.fiRolId, r.fcCodigo AS fcRolCodigo, r.fcNombre AS fcRolNombre,
         u.fiSucursalId, s.fcNombre AS fcSucursalNombre,
         u.fbEsLocal, u.fbDebeCambiarClave, u.fbActivo, u.fdUltimoAcceso, u.fdCreado, u.fdModificado,
         IF(u.fcClaveHash IS NULL OR u.fcClaveHash = '', 0, 1) AS fbTieneClave
  FROM usuario u
  JOIN rol r ON r.fiId = u.fiRolId
  LEFT JOIN sucursal s ON s.fiId = u.fiSucursalId
  WHERE u.fiId = p_fiId;
END$$

-- Crea (p_fiId <= 0) o edita un operador/encargado. Nuevo: p_fcClaveHash obligatorio y queda fbDebeCambiarClave = 1.
-- Edición: no cambia la clave (para eso sp_montacargas_usuario_clave). El nombre de usuario y el AD no pueden coincidir
-- con el fcUsuario NI con el fcActiveDirectory de ningún otro usuario (se suplantaría en el login).
CREATE PROCEDURE sp_montacargas_usuario_guardar(
  IN p_fiId INT, IN p_fcUsuario VARCHAR(100), IN p_fcActiveDirectory VARCHAR(100), IN p_fcNombre VARCHAR(150),
  IN p_fcCorreo VARCHAR(150), IN p_fcTelefono VARCHAR(40), IN p_fiRolId INT, IN p_fiSucursalId INT,
  IN p_fcClaveHash VARCHAR(128), IN p_fcIp VARCHAR(45), IN p_fiUsuarioId INT)
proc: BEGIN
  DECLARE v_id INT;
  DECLARE v_usr VARCHAR(100);
  DECLARE v_ad VARCHAR(100);
  DECLARE v_hash VARCHAR(128);
  DECLARE v_actor VARCHAR(100);
  DECLARE v_rolCodigo VARCHAR(30);
  DECLARE v_choque INT DEFAULT 0;
  DECLARE v_existe INT;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SELECT 500 AS fiCodigo, 'Ocurrió un error al guardar el usuario' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
  END;

  SELECT u.fcUsuario INTO v_actor
  FROM usuario u
  JOIN rol r ON r.fiId = u.fiRolId AND r.fbActivo = 1
  WHERE u.fiId = p_fiUsuarioId AND u.fbActivo = 1
    AND (r.fcCodigo = 'ADMIN' OR EXISTS (
          SELECT 1 FROM rolpermiso rp JOIN pantalla p ON p.fiId = rp.fiPantallaId AND p.fbActivo = 1
          WHERE rp.fiRolId = r.fiId AND p.fcCodigo = 'MONTACARGAS_USUARIOS'));
  IF v_actor IS NULL THEN
    SELECT 403 AS fiCodigo, 'No tiene permiso para administrar usuarios de montacargas' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  SET v_usr = NULLIF(TRIM(IFNULL(p_fcUsuario, '')), '');
  SET v_ad = NULLIF(TRIM(IFNULL(p_fcActiveDirectory, '')), '');
  SET v_hash = NULLIF(TRIM(IFNULL(p_fcClaveHash, '')), '');

  IF v_usr IS NULL THEN
    SELECT 400 AS fiCodigo, 'El usuario es obligatorio' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF TRIM(IFNULL(p_fcNombre, '')) = '' THEN
    SELECT 400 AS fiCodigo, 'El nombre es obligatorio' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  SELECT fcCodigo INTO v_rolCodigo FROM rol
   WHERE fiId = p_fiRolId AND fbActivo = 1 AND fcCodigo IN ('MONTACARGAS', 'MONTACARGAS_REVISOR');
  IF v_rolCodigo IS NULL THEN
    SELECT 400 AS fiCodigo, 'Seleccione el rol: operador o encargado de montacargas' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF IFNULL(p_fiSucursalId, 0) <= 0 OR NOT EXISTS (SELECT 1 FROM sucursal WHERE fiId = p_fiSucursalId AND fbActivo = 1) THEN
    SELECT 400 AS fiCodigo, 'La sucursal es obligatoria' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF IFNULL(p_fiId, 0) <= 0 AND v_hash IS NULL THEN
    SELECT 400 AS fiCodigo, 'La contraseña es obligatoria' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  START TRANSACTION;

  IF IFNULL(p_fiId, 0) > 0 THEN
    -- Se bloquea el usuario y se verifica que su rol ACTUAL sea del módulo (si no, para este actor "no existe").
    SELECT COUNT(*) INTO v_existe
    FROM usuario u JOIN rol r ON r.fiId = u.fiRolId
    WHERE u.fiId = p_fiId AND r.fcCodigo IN ('MONTACARGAS', 'MONTACARGAS_REVISOR')
    FOR UPDATE;
    IF v_existe = 0 THEN
      ROLLBACK;
      SELECT 404 AS fiCodigo, 'El usuario no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
    END IF;
  END IF;

  -- Choque con otro usuario: nombre o AD contra fcUsuario y fcActiveDirectory (la colación ya ignora mayúsculas).
  -- FOR UPDATE bloquea también los huecos del índice: dos altas con el mismo nombre se atienden una tras otra.
  SELECT COUNT(*) INTO v_choque
  FROM usuario
  WHERE fiId <> IFNULL(p_fiId, 0)
    AND (fcUsuario = v_usr OR fcActiveDirectory = v_usr
         OR (v_ad IS NOT NULL AND (fcUsuario = v_ad OR fcActiveDirectory = v_ad)))
  FOR UPDATE;
  IF v_choque > 0 THEN
    ROLLBACK;
    SELECT 409 AS fiCodigo, 'Ese usuario ya existe; pida al administrador que le asigne el rol' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;

  IF IFNULL(p_fiId, 0) <= 0 THEN
    INSERT INTO usuario (fcUsuario, fcActiveDirectory, fcNombre, fcCorreo, fcTelefono, fiRolId, fiSucursalId,
                         fbEsLocal, fcClaveHash, fbDebeCambiarClave, fiCreadoPor, fbActivo)
    VALUES (v_usr, v_ad, TRIM(p_fcNombre), NULLIF(TRIM(p_fcCorreo), ''), NULLIF(TRIM(p_fcTelefono), ''), p_fiRolId, p_fiSucursalId,
            1, v_hash, 1, p_fiUsuarioId, 1);
    SET v_id = LAST_INSERT_ID();
    INSERT INTO bitacoraacceso (fiUsuarioId, fcUsuario, fcAccion, fcIp, fcDetalle)
    VALUES (p_fiUsuarioId, v_actor, 'MC_USUARIO_CREAR', p_fcIp,
            LEFT(CONCAT('Creó el usuario ', v_usr, ' (', v_id, '), rol ', v_rolCodigo, ', sucursal ', p_fiSucursalId), 500));
    COMMIT;
    SELECT 201 AS fiCodigo, 'Usuario creado correctamente' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('usuario', v_id) AS fjData;
  ELSE
    UPDATE usuario SET
      fcUsuario = v_usr,
      fcActiveDirectory = v_ad,
      fcNombre = TRIM(p_fcNombre),
      fcCorreo = NULLIF(TRIM(p_fcCorreo), ''),
      fcTelefono = NULLIF(TRIM(p_fcTelefono), ''),
      fiRolId = p_fiRolId,
      fiSucursalId = p_fiSucursalId,
      fdModificado = NOW(),
      fiModificadoPor = p_fiUsuarioId
    WHERE fiId = p_fiId;
    INSERT INTO bitacoraacceso (fiUsuarioId, fcUsuario, fcAccion, fcIp, fcDetalle)
    VALUES (p_fiUsuarioId, v_actor, 'MC_USUARIO_EDITAR', p_fcIp,
            LEFT(CONCAT('Editó el usuario ', v_usr, ' (', p_fiId, '), rol ', v_rolCodigo, ', sucursal ', p_fiSucursalId), 500));
    COMMIT;
    SELECT 200 AS fiCodigo, 'Usuario actualizado correctamente' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('usuario', p_fiId) AS fjData;
  END IF;
END$$

CREATE PROCEDURE sp_montacargas_usuario_activar(IN p_fiId INT, IN p_fbActivo TINYINT, IN p_fcIp VARCHAR(45), IN p_fiUsuarioId INT)
proc: BEGIN
  DECLARE v_actor VARCHAR(100);
  DECLARE v_usr VARCHAR(100);
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SELECT 500 AS fiCodigo, 'Ocurrió un error al cambiar el estado del usuario' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
  END;

  SELECT u.fcUsuario INTO v_actor
  FROM usuario u
  JOIN rol r ON r.fiId = u.fiRolId AND r.fbActivo = 1
  WHERE u.fiId = p_fiUsuarioId AND u.fbActivo = 1
    AND (r.fcCodigo = 'ADMIN' OR EXISTS (
          SELECT 1 FROM rolpermiso rp JOIN pantalla p ON p.fiId = rp.fiPantallaId AND p.fbActivo = 1
          WHERE rp.fiRolId = r.fiId AND p.fcCodigo = 'MONTACARGAS_USUARIOS'));
  IF v_actor IS NULL THEN
    SELECT 403 AS fiCodigo, 'No tiene permiso para administrar usuarios de montacargas' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF p_fiId = p_fiUsuarioId THEN
    SELECT 400 AS fiCodigo, 'No puede cambiar el estado de su propio usuario' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  START TRANSACTION;
  SELECT u.fcUsuario INTO v_usr
  FROM usuario u JOIN rol r ON r.fiId = u.fiRolId
  WHERE u.fiId = p_fiId AND r.fcCodigo IN ('MONTACARGAS', 'MONTACARGAS_REVISOR')
  FOR UPDATE;
  IF v_usr IS NULL THEN
    ROLLBACK;
    SELECT 404 AS fiCodigo, 'El usuario no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  UPDATE usuario SET fbActivo = IF(IFNULL(p_fbActivo, 0) = 1, 1, 0), fdModificado = NOW(), fiModificadoPor = p_fiUsuarioId
   WHERE fiId = p_fiId;
  INSERT INTO bitacoraacceso (fiUsuarioId, fcUsuario, fcAccion, fcIp, fcDetalle)
  VALUES (p_fiUsuarioId, v_actor, IF(IFNULL(p_fbActivo, 0) = 1, 'MC_USUARIO_ACTIVAR', 'MC_USUARIO_DESACTIVAR'), p_fcIp,
          LEFT(CONCAT(IF(IFNULL(p_fbActivo, 0) = 1, 'Activó', 'Desactivó'), ' el usuario ', v_usr, ' (', p_fiId, ')'), 500));
  COMMIT;
  SELECT 200 AS fiCodigo, IF(IFNULL(p_fbActivo, 0) = 1, 'Usuario activado', 'Usuario desactivado') AS fcMensaje, 1 AS fbSucces,
         JSON_OBJECT('usuario', p_fiId) AS fjData;
END$$

-- Restablece la contraseña (hash ya calculado en la aplicación) y obliga a cambiarla en el próximo ingreso.
CREATE PROCEDURE sp_montacargas_usuario_clave(IN p_fiId INT, IN p_fcClaveHash VARCHAR(128), IN p_fcIp VARCHAR(45), IN p_fiUsuarioId INT)
proc: BEGIN
  DECLARE v_actor VARCHAR(100);
  DECLARE v_usr VARCHAR(100);
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SELECT 500 AS fiCodigo, 'Ocurrió un error al restablecer la contraseña' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
  END;

  SELECT u.fcUsuario INTO v_actor
  FROM usuario u
  JOIN rol r ON r.fiId = u.fiRolId AND r.fbActivo = 1
  WHERE u.fiId = p_fiUsuarioId AND u.fbActivo = 1
    AND (r.fcCodigo = 'ADMIN' OR EXISTS (
          SELECT 1 FROM rolpermiso rp JOIN pantalla p ON p.fiId = rp.fiPantallaId AND p.fbActivo = 1
          WHERE rp.fiRolId = r.fiId AND p.fcCodigo = 'MONTACARGAS_USUARIOS'));
  IF v_actor IS NULL THEN
    SELECT 403 AS fiCodigo, 'No tiene permiso para administrar usuarios de montacargas' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF TRIM(IFNULL(p_fcClaveHash, '')) = '' THEN
    SELECT 400 AS fiCodigo, 'La contraseña es obligatoria' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  START TRANSACTION;
  SELECT u.fcUsuario INTO v_usr
  FROM usuario u JOIN rol r ON r.fiId = u.fiRolId
  WHERE u.fiId = p_fiId AND r.fcCodigo IN ('MONTACARGAS', 'MONTACARGAS_REVISOR')
  FOR UPDATE;
  IF v_usr IS NULL THEN
    ROLLBACK;
    SELECT 404 AS fiCodigo, 'El usuario no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  UPDATE usuario SET fcClaveHash = TRIM(p_fcClaveHash), fbEsLocal = 1, fbDebeCambiarClave = 1,
                     fdModificado = NOW(), fiModificadoPor = p_fiUsuarioId
   WHERE fiId = p_fiId;
  INSERT INTO bitacoraacceso (fiUsuarioId, fcUsuario, fcAccion, fcIp, fcDetalle)
  VALUES (p_fiUsuarioId, v_actor, 'MC_USUARIO_CLAVE', p_fcIp, LEFT(CONCAT('Restableció la contraseña de ', v_usr, ' (', p_fiId, ')'), 500));
  COMMIT;
  SELECT 200 AS fiCodigo, 'Contraseña restablecida; deberá cambiarla al ingresar' AS fcMensaje, 1 AS fbSucces,
         JSON_OBJECT('usuario', p_fiId) AS fjData;
END$$

DELIMITER ;
