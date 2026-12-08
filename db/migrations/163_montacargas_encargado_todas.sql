-- 163: el encargado de montacargas (MONTACARGAS_REVISOR) puede quedar SIN sucursal = ve todas las sucursales
--      (ej. el taller atiende las anomalías de todas). El operador (MONTACARGAS) sigue con sucursal obligatoria.
--  * sp_montacargas_usuario_guardar (versión de 157): p_fiSucursalId NULL o 0 se acepta solo para el encargado.
--  Alcance, listados y correos ya tratan "sin sucursal" como todas (mig 157/158). Idempotente.
SET NAMES utf8mb4;

DROP PROCEDURE IF EXISTS sp_montacargas_usuario_guardar;

DELIMITER $$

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
  DECLARE v_suc INT;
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
  -- Sin sucursal (NULL o 0) = todas: solo para el encargado. El operador siempre trabaja en una sucursal.
  SET v_suc = NULLIF(IFNULL(p_fiSucursalId, 0), 0);
  IF v_suc IS NULL AND v_rolCodigo <> 'MONTACARGAS_REVISOR' THEN
    SELECT 400 AS fiCodigo, 'La sucursal es obligatoria para el operador' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF v_suc IS NOT NULL AND NOT EXISTS (SELECT 1 FROM sucursal WHERE fiId = v_suc AND fbActivo = 1) THEN
    SELECT 400 AS fiCodigo, 'La sucursal no es válida' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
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
    VALUES (v_usr, v_ad, TRIM(p_fcNombre), NULLIF(TRIM(p_fcCorreo), ''), NULLIF(TRIM(p_fcTelefono), ''), p_fiRolId, v_suc,
            1, v_hash, 1, p_fiUsuarioId, 1);
    SET v_id = LAST_INSERT_ID();
    INSERT INTO bitacoraacceso (fiUsuarioId, fcUsuario, fcAccion, fcIp, fcDetalle)
    VALUES (p_fiUsuarioId, v_actor, 'MC_USUARIO_CREAR', p_fcIp,
            LEFT(CONCAT('Creó el usuario ', v_usr, ' (', v_id, '), rol ', v_rolCodigo, ', sucursal ', IFNULL(v_suc, 'todas')), 500));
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
      fiSucursalId = v_suc,
      fdModificado = NOW(),
      fiModificadoPor = p_fiUsuarioId
    WHERE fiId = p_fiId;
    INSERT INTO bitacoraacceso (fiUsuarioId, fcUsuario, fcAccion, fcIp, fcDetalle)
    VALUES (p_fiUsuarioId, v_actor, 'MC_USUARIO_EDITAR', p_fcIp,
            LEFT(CONCAT('Editó el usuario ', v_usr, ' (', p_fiId, '), rol ', v_rolCodigo, ', sucursal ', IFNULL(v_suc, 'todas')), 500));
    COMMIT;
    SELECT 200 AS fiCodigo, 'Usuario actualizado correctamente' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('usuario', p_fiId) AS fjData;
  END IF;
END$$

DELIMITER ;

CALL sp_migracion_registrar(163, '163_montacargas_encargado_todas');
