-- 156: modo de envío de correos (PRUEBA = todo al buzón de pruebas, REAL = a cada persona).
-- Tabla aparte de parametro: los parámetros los puede editar quien tenga CATALOGOS y esto es solo de ADMIN.
-- Idempotente: no pisa lo que ya eligió el administrador.
SET NAMES utf8mb4;

CREATE TABLE IF NOT EXISTS correoconfiguracion (
  fiId INT NOT NULL,
  fcModo VARCHAR(10) NOT NULL DEFAULT 'PRUEBA' COMMENT 'PRUEBA o REAL',
  fcCorreoPruebas VARCHAR(250) NOT NULL,
  fdCreado DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  fdModificado DATETIME NULL,
  fiModificadoPor INT NULL,
  fbActivo TINYINT(1) NOT NULL DEFAULT 1,
  PRIMARY KEY (fiId)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

INSERT IGNORE INTO correoconfiguracion (fiId, fcModo, fcCorreoPruebas)
VALUES (1, 'PRUEBA', 'desarrollador.sr01@fefasa.hn');

DROP PROCEDURE IF EXISTS sp_correo_configuracion_obtener;
DROP PROCEDURE IF EXISTS sp_correo_configuracion_guardar;

DELIMITER $$

CREATE PROCEDURE sp_correo_configuracion_obtener()
proc: BEGIN
  IF NOT EXISTS (SELECT 1 FROM correoconfiguracion WHERE fiId = 1) THEN
    SELECT 404 AS fiCodigo, 'No hay configuración de correo' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;
  SELECT c.fcModo, c.fcCorreoPruebas, c.fdModificado, u.fcNombre AS fcModificadoPor
    FROM correoconfiguracion c
    LEFT JOIN usuario u ON u.fiId = c.fiModificadoPor
   WHERE c.fiId = 1;
END$$

CREATE PROCEDURE sp_correo_configuracion_guardar(
  IN p_fcModo VARCHAR(10),
  IN p_fcCorreoPruebas VARCHAR(250),
  IN p_fiUsuarioId INT,
  IN p_fcIp VARCHAR(45)
)
proc: BEGIN
  DECLARE v_usuario VARCHAR(100);
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SELECT 500 AS fiCodigo, 'Ocurrió un error al guardar la configuración de correo' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
  END;

  SELECT u.fcUsuario INTO v_usuario
    FROM usuario u
    JOIN rol r ON r.fiId = u.fiRolId
   WHERE u.fiId = p_fiUsuarioId AND u.fbActivo = 1 AND r.fbActivo = 1 AND r.fcCodigo = 'ADMIN';

  IF v_usuario IS NULL THEN
    SELECT 403 AS fiCodigo, 'Solo un administrador puede cambiar el envío de correos' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;
  IF IFNULL(p_fcModo, '') NOT IN ('PRUEBA', 'REAL') THEN
    SELECT 400 AS fiCodigo, 'Elija a dónde se envían los correos' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;
  IF TRIM(IFNULL(p_fcCorreoPruebas, '')) NOT REGEXP '^[^@[:space:],;]+@[^@[:space:],;]+[.][^@[:space:],;]+$' THEN
    SELECT 400 AS fiCodigo, 'El correo de pruebas no es válido' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;

  START TRANSACTION;
  UPDATE correoconfiguracion
     SET fcModo = p_fcModo, fcCorreoPruebas = TRIM(p_fcCorreoPruebas), fdModificado = NOW(), fiModificadoPor = p_fiUsuarioId
   WHERE fiId = 1;
  INSERT INTO bitacoraacceso (fiUsuarioId, fcUsuario, fcAccion, fcIp, fcDetalle)
  VALUES (p_fiUsuarioId, v_usuario, 'CORREO_MODO', p_fcIp, CONCAT(p_fcModo, ' · pruebas: ', TRIM(p_fcCorreoPruebas)));
  COMMIT;

  SELECT 200 AS fiCodigo,
         IF(p_fcModo = 'REAL', 'Los correos se enviarán a cada persona', 'Los correos se enviarán al buzón de pruebas') AS fcMensaje,
         1 AS fbSucces, NULL AS fjData;
END$$

DELIMITER ;
