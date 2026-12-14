-- 166: sesión compartida con el Portal FEFASA (cookie fefasa_sso).
--  * sp_seguridad_usuario_rol_hub: al entrar desde el portal, el rol de FaraFix pasa a ser el que el hub
--    (API-GestionUsuarios-FF, plataforma 'farafix') tiene para el usuario. Así lo lee también
--    PermisosClaimsTransformation en cada petición.
--    - 404 si el código de rol no existe o está inactivo en FaraFix (no se entra por el portal).
--    - 404 si el usuario no existe o está inactivo.
--    - 200 sin cambios si ya tiene ese rol; 200 'Rol actualizado' si lo cambió.
-- Idempotente.
SET NAMES utf8mb4;

DROP PROCEDURE IF EXISTS sp_seguridad_usuario_rol_hub;

DELIMITER $$

CREATE PROCEDURE sp_seguridad_usuario_rol_hub(IN p_fiUsuarioId INT, IN p_fcRolCodigo VARCHAR(30))
proc: BEGIN
  DECLARE v_rol INT;
  DECLARE v_actual INT;

  SELECT r.fiId INTO v_rol
  FROM rol r
  WHERE r.fcCodigo = TRIM(IFNULL(p_fcRolCodigo, '')) AND r.fbActivo = 1
  LIMIT 1;

  IF v_rol IS NULL THEN
    SELECT 404 AS fiCodigo, 'El rol del portal no existe o está inactivo en FaraFix' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;

  SELECT u.fiRolId INTO v_actual
  FROM usuario u
  WHERE u.fiId = p_fiUsuarioId AND u.fbActivo = 1;

  IF v_actual IS NULL THEN
    SELECT 404 AS fiCodigo, 'Usuario no encontrado o inactivo' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;

  IF v_actual = v_rol THEN
    SELECT 200 AS fiCodigo, 'Sin cambios' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;

  UPDATE usuario
  SET fiRolId = v_rol, fdModificado = NOW(), fiModificadoPor = p_fiUsuarioId
  WHERE fiId = p_fiUsuarioId;

  SELECT 200 AS fiCodigo, 'Rol actualizado' AS fcMensaje, 1 AS fbSucces,
         JSON_OBJECT('fiRolAnterior', v_actual, 'fiRolNuevo', v_rol) AS fjData;
END$$

DELIMITER ;

CALL sp_migracion_registrar(166, '166_sesion_portal_rol_hub');
