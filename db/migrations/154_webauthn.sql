-- 154: biométricos (WebAuthn / passkeys). Solo se guarda la llave pública; la huella o el rostro nunca salen del dispositivo.
-- Idempotente.
SET NAMES utf8mb4;

CREATE TABLE IF NOT EXISTS usuariocredencial (
  fiId INT NOT NULL AUTO_INCREMENT,
  fiUsuarioId INT NOT NULL,
  fcCredencialId VARCHAR(512) CHARACTER SET ascii COLLATE ascii_bin NOT NULL COMMENT 'base64url; distingue mayúsculas',
  fcLlavePublica TEXT NOT NULL COMMENT 'llave pública COSE en base64',
  fiContadorFirmas BIGINT NOT NULL DEFAULT 0,
  fcNombreDispositivo VARCHAR(100) NOT NULL,
  fcTransportes VARCHAR(100) NULL,
  fdUltimoUso DATETIME NULL,
  fdCreado DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  fiCreadoPor INT NULL,
  fdModificado DATETIME NULL,
  fiModificadoPor INT NULL,
  fbActivo TINYINT(1) NOT NULL DEFAULT 1,
  PRIMARY KEY (fiId),
  UNIQUE KEY uk_usuariocredencial_credencial (fcCredencialId),
  KEY ix_usuariocredencial_usuario (fiUsuarioId, fbActivo),
  CONSTRAINT fk_usuariocredencial_usuario FOREIGN KEY (fiUsuarioId) REFERENCES usuario (fiId)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

INSERT IGNORE INTO parametro (fcClave, fcValor, fcDescripcion, fbActivo) VALUES
  ('WEBAUTHN_MAX_DISPOSITIVOS', '5', 'Máximo de biométricos activos por usuario', 1);

DROP PROCEDURE IF EXISTS sp_webauthn_listar;
DROP PROCEDURE IF EXISTS sp_webauthn_guardar;
DROP PROCEDURE IF EXISTS sp_webauthn_obtener;
DROP PROCEDURE IF EXISTS sp_webauthn_usar;
DROP PROCEDURE IF EXISTS sp_webauthn_desactivar;

DELIMITER $$

-- Biométricos activos del usuario (2.º result set) y resumen fiMaximo / fbPuedeRegistrar (3.º).
CREATE PROCEDURE sp_webauthn_listar(IN p_fiUsuarioId INT)
proc: BEGIN
  IF NOT EXISTS (SELECT 1 FROM usuario WHERE fiId = p_fiUsuarioId AND fbActivo = 1) THEN
    SELECT 404 AS fiCodigo, 'El usuario no existe o está inactivo' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;

  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;

  SELECT c.fiId, c.fiUsuarioId, c.fcCredencialId, c.fcNombreDispositivo, c.fcTransportes, c.fdUltimoUso, c.fdCreado
  FROM usuariocredencial c
  WHERE c.fiUsuarioId = p_fiUsuarioId AND c.fbActivo = 1
  ORDER BY c.fdCreado DESC, c.fiId DESC;

  SELECT IFNULL((SELECT CAST(fcValor AS SIGNED) FROM parametro
                 WHERE fcClave = 'WEBAUTHN_MAX_DISPOSITIVOS' AND fbActivo = 1 LIMIT 1), 5) AS fiMaximo,
         CASE WHEN u.fbDebeCambiarClave = 0
                   AND (IFNULL(u.fcClaveHash, '') <> '' OR IFNULL(u.fcActiveDirectory, '') <> '')
              THEN 1 ELSE 0 END AS fbPuedeRegistrar
  FROM usuario u WHERE u.fiId = p_fiUsuarioId;
END$$

CREATE PROCEDURE sp_webauthn_guardar(
  IN p_fcCredencialId VARCHAR(512) CHARACTER SET ascii COLLATE ascii_bin,
  IN p_fcLlavePublica TEXT,
  IN p_fiContadorFirmas BIGINT,
  IN p_fcNombreDispositivo VARCHAR(100),
  IN p_fcTransportes VARCHAR(100),
  IN p_fiUsuarioId INT
)
proc: BEGIN
  DECLARE v_id INT;
  DECLARE v_max INT DEFAULT 5;
  DECLARE v_total INT DEFAULT 0;
  DECLARE v_puede TINYINT;
  DECLARE EXIT HANDLER FOR 1062
  BEGIN
    ROLLBACK;
    SELECT 409 AS fiCodigo, 'Este biométrico ya está registrado' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
  END;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SELECT 500 AS fiCodigo, 'Ocurrió un error al guardar el biométrico' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
  END;

  IF TRIM(IFNULL(p_fcCredencialId,'')) = '' OR TRIM(IFNULL(p_fcLlavePublica,'')) = '' THEN
    SELECT 400 AS fiCodigo, 'El biométrico no es válido' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;
  IF CHAR_LENGTH(TRIM(IFNULL(p_fcNombreDispositivo,''))) < 2 THEN
    SELECT 400 AS fiCodigo, 'El nombre del dispositivo es obligatorio' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;

  START TRANSACTION;
  -- Bloquea la fila del usuario: dos registros a la vez no pueden pasarse del máximo.
  SELECT CASE WHEN fbDebeCambiarClave = 0
                   AND (IFNULL(fcClaveHash, '') <> '' OR IFNULL(fcActiveDirectory, '') <> '')
              THEN 1 ELSE 0 END
    INTO v_puede
  FROM usuario WHERE fiId = p_fiUsuarioId AND fbActivo = 1 FOR UPDATE;

  IF v_puede IS NULL THEN
    ROLLBACK;
    SELECT 404 AS fiCodigo, 'El usuario no existe o está inactivo' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;
  IF v_puede = 0 THEN
    ROLLBACK;
    SELECT 403 AS fiCodigo, 'Primero debe crear su clave personal' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;

  SET v_max = IFNULL((SELECT CAST(fcValor AS SIGNED) FROM parametro
                      WHERE fcClave = 'WEBAUTHN_MAX_DISPOSITIVOS' AND fbActivo = 1 LIMIT 1), 5);
  SELECT COUNT(*) INTO v_total FROM usuariocredencial WHERE fiUsuarioId = p_fiUsuarioId AND fbActivo = 1;
  IF v_total >= v_max THEN
    ROLLBACK;
    SELECT 409 AS fiCodigo, CONCAT('Solo puede tener ', v_max, ' biométricos. Elimine uno para agregar otro.') AS fcMensaje,
           0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;

  INSERT INTO usuariocredencial
    (fiUsuarioId, fcCredencialId, fcLlavePublica, fiContadorFirmas, fcNombreDispositivo, fcTransportes, fiCreadoPor)
  VALUES
    (p_fiUsuarioId, p_fcCredencialId, p_fcLlavePublica, IFNULL(p_fiContadorFirmas, 0), TRIM(p_fcNombreDispositivo),
     NULLIF(TRIM(p_fcTransportes), ''), p_fiUsuarioId);
  SET v_id = LAST_INSERT_ID();
  COMMIT;
  SELECT 201 AS fiCodigo, 'Biométrico registrado correctamente' AS fcMensaje, 1 AS fbSucces,
         JSON_OBJECT('usuariocredencial', v_id) AS fjData;
END$$

-- Para entrar: credencial, usuario y rol activos, y sin clave pendiente de crear. Mensaje único para no revelar cuál falló.
CREATE PROCEDURE sp_webauthn_obtener(IN p_fcCredencialId VARCHAR(512) CHARACTER SET ascii COLLATE ascii_bin)
proc: BEGIN
  DECLARE v_id INT;

  SELECT c.fiId INTO v_id
  FROM usuariocredencial c
  INNER JOIN usuario u ON u.fiId = c.fiUsuarioId AND u.fbActivo = 1 AND u.fbDebeCambiarClave = 0
  INNER JOIN rol r ON r.fiId = u.fiRolId AND r.fbActivo = 1
  WHERE c.fcCredencialId = p_fcCredencialId AND c.fbActivo = 1
  LIMIT 1;

  IF v_id IS NULL THEN
    SELECT 404 AS fiCodigo, 'No se pudo verificar el biométrico' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;

  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('usuariocredencial', v_id) AS fjData;
  SELECT c.fiId, c.fiUsuarioId, c.fcCredencialId, c.fcLlavePublica, c.fiContadorFirmas,
         c.fcNombreDispositivo, c.fcTransportes, c.fdUltimoUso, c.fdCreado
  FROM usuariocredencial c WHERE c.fiId = v_id;
END$$

-- El contador solo puede avanzar (0 fijo = el autenticador no lo usa): corta copias y repeticiones, aun con dos entradas a la vez.
CREATE PROCEDURE sp_webauthn_usar(IN p_fiId INT, IN p_fiContadorFirmas BIGINT, IN p_fiUsuarioId INT)
proc: BEGIN
  DECLARE v_actual BIGINT;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SELECT 500 AS fiCodigo, 'Ocurrió un error al usar el biométrico' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
  END;

  START TRANSACTION;
  SELECT fiContadorFirmas INTO v_actual
  FROM usuariocredencial
  WHERE fiId = p_fiId AND fiUsuarioId = p_fiUsuarioId AND fbActivo = 1 FOR UPDATE;

  IF v_actual IS NULL OR p_fiContadorFirmas IS NULL
     OR NOT (p_fiContadorFirmas > v_actual OR (p_fiContadorFirmas = 0 AND v_actual = 0)) THEN
    ROLLBACK;
    SELECT 409 AS fiCodigo, 'No se pudo verificar el biométrico' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;

  UPDATE usuariocredencial
  SET fiContadorFirmas = p_fiContadorFirmas, fdUltimoUso = NOW(), fdModificado = NOW(), fiModificadoPor = p_fiUsuarioId
  WHERE fiId = p_fiId;
  COMMIT;
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('usuariocredencial', p_fiId) AS fjData;
END$$

CREATE PROCEDURE sp_webauthn_desactivar(IN p_fiId INT, IN p_fiUsuarioId INT)
proc: BEGIN
  DECLARE v_filas INT DEFAULT 0;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    SELECT 500 AS fiCodigo, 'Ocurrió un error al eliminar el biométrico' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
  END;

  UPDATE usuariocredencial
  SET fbActivo = 0, fdModificado = NOW(), fiModificadoPor = p_fiUsuarioId
  WHERE fiId = p_fiId AND fiUsuarioId = p_fiUsuarioId AND fbActivo = 1;
  SET v_filas = ROW_COUNT();

  IF v_filas = 0 THEN
    SELECT 404 AS fiCodigo, 'El biométrico no existe o ya fue eliminado' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;
  SELECT 200 AS fiCodigo, 'Biométrico eliminado' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('usuariocredencial', p_fiId) AS fjData;
END$$

DELIMITER ;
