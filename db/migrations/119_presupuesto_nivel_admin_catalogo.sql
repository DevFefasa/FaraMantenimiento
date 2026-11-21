-- 119 (respuestas 2026-11-20): ajustes a la aprobación escalonada de la 118.
--  * ADMIN puede aprobar, rechazar o escalar en cualquier nivel (actúa como el nivel actual: aplica su límite).
--  * Catálogo "Niveles de aprobación" (Catálogos): listar, obtener, guardar y activar presupuestonivel.
--    Guardar elige rol O usuario (no ambos) y escribe el monto límite en parametro (fcClaveMonto);
--    vacío = sin límite definido. Un nivel nuevo usa la clave APROBACION_MONTO_NIVEL<n>.
-- Idempotente.

SET NAMES utf8mb4;

DROP FUNCTION IF EXISTS fn_presupuesto_es_aprobador;
DROP PROCEDURE IF EXISTS sp_catalogo_presupuestonivel_listar;
DROP PROCEDURE IF EXISTS sp_catalogo_presupuestonivel_obtener;
DROP PROCEDURE IF EXISTS sp_catalogo_presupuestonivel_guardar;
DROP PROCEDURE IF EXISTS sp_catalogo_presupuestonivel_activar;
DELIMITER $$

-- 1 si el usuario aprueba en ese nivel: usuario asignado, rol del nivel o ADMIN (mig 119).
CREATE FUNCTION fn_presupuesto_es_aprobador(p_fiNivel INT, p_fiUsuarioId INT) RETURNS TINYINT
READS SQL DATA
BEGIN
  RETURN EXISTS (SELECT 1 FROM presupuestonivel n
                   JOIN usuario u ON u.fiId = p_fiUsuarioId AND u.fbActivo = 1
                   LEFT JOIN rol r ON r.fiId = u.fiRolId
                  WHERE n.fiNivel = p_fiNivel AND n.fbActivo = 1
                    AND (n.fiUsuarioId = u.fiId
                         OR (n.fiRolId IS NOT NULL AND n.fiRolId = u.fiRolId)
                         OR r.fcCodigo = 'ADMIN'));
END$$

CREATE PROCEDURE sp_catalogo_presupuestonivel_listar(IN p_fbSoloActivos TINYINT)
BEGIN
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;
  SELECT n.fiId, n.fiNivel, n.fcNombre, n.fiRolId, r.fcNombre AS fcRolNombre, n.fiUsuarioId, u.fcNombre AS fcUsuarioNombre,
         n.fcClaveMonto, pa.fcValor AS fcMontoLimite,
         IF(n.fbActivo = 1 AND (n.fiRolId IS NOT NULL OR n.fiUsuarioId IS NOT NULL)
            AND fn_presupuesto_nivel_siguiente(n.fiNivel) IS NULL, 1, 0) AS fbUltimo,
         n.fbActivo, n.fdCreado, n.fdModificado
    FROM presupuestonivel n
    LEFT JOIN rol r ON r.fiId = n.fiRolId
    LEFT JOIN usuario u ON u.fiId = n.fiUsuarioId
    LEFT JOIN parametro pa ON pa.fcClave = n.fcClaveMonto
   WHERE IFNULL(p_fbSoloActivos, 0) = 0 OR n.fbActivo = 1
   ORDER BY n.fiNivel;
END$$

CREATE PROCEDURE sp_catalogo_presupuestonivel_obtener(IN p_fiId INT)
proc: BEGIN
  IF p_fiId IS NULL OR p_fiId <= 0 OR NOT EXISTS (SELECT 1 FROM presupuestonivel WHERE fiId = p_fiId) THEN
    SELECT 404 AS fiCodigo, 'El nivel de aprobación no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('presupuestonivel', p_fiId) AS fjData;
  SELECT n.fiId, n.fiNivel, n.fcNombre, n.fiRolId, r.fcNombre AS fcRolNombre, n.fiUsuarioId, u.fcNombre AS fcUsuarioNombre,
         n.fcClaveMonto, pa.fcValor AS fcMontoLimite,
         IF(n.fbActivo = 1 AND (n.fiRolId IS NOT NULL OR n.fiUsuarioId IS NOT NULL)
            AND fn_presupuesto_nivel_siguiente(n.fiNivel) IS NULL, 1, 0) AS fbUltimo,
         n.fbActivo, n.fdCreado, n.fdModificado
    FROM presupuestonivel n
    LEFT JOIN rol r ON r.fiId = n.fiRolId
    LEFT JOIN usuario u ON u.fiId = n.fiUsuarioId
    LEFT JOIN parametro pa ON pa.fcClave = n.fcClaveMonto
   WHERE n.fiId = p_fiId;
END$$

CREATE PROCEDURE sp_catalogo_presupuestonivel_guardar(
  IN p_fiId INT,
  IN p_fiNivel INT,
  IN p_fcNombre VARCHAR(100),
  IN p_fiRolId INT,
  IN p_fiUsuarioIdRef INT,
  IN p_fcMontoLimite VARCHAR(50),
  IN p_fiUsuarioId INT
)
proc: BEGIN
  DECLARE v_id INT; DECLARE v_clave VARCHAR(50); DECLARE v_monto VARCHAR(50);
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN ROLLBACK; SELECT 500 AS fiCodigo, 'Ocurrió un error al guardar el nivel de aprobación' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; END;

  SET v_monto = REPLACE(TRIM(IFNULL(p_fcMontoLimite,'')), ',', '');
  IF p_fiNivel IS NULL OR p_fiNivel <= 0 THEN
    SELECT 400 AS fiCodigo, 'El nivel debe ser un número mayor que cero' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF TRIM(IFNULL(p_fcNombre,'')) = '' THEN
    SELECT 400 AS fiCodigo, 'El nombre es obligatorio' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF IFNULL(p_fiRolId,0) > 0 AND IFNULL(p_fiUsuarioIdRef,0) > 0 THEN
    SELECT 400 AS fiCodigo, 'Elija un rol o un usuario, no ambos' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF IFNULL(p_fiRolId,0) > 0 AND NOT EXISTS (SELECT 1 FROM rol WHERE fiId = p_fiRolId) THEN
    SELECT 404 AS fiCodigo, 'El rol no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF IFNULL(p_fiUsuarioIdRef,0) > 0 AND NOT EXISTS (SELECT 1 FROM usuario WHERE fiId = p_fiUsuarioIdRef AND fbActivo = 1) THEN
    SELECT 404 AS fiCodigo, 'El usuario no existe o está inactivo' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF v_monto <> '' AND v_monto NOT REGEXP '^[0-9]+(\\.[0-9]{1,2})?$' THEN
    SELECT 400 AS fiCodigo, 'El monto límite debe ser un número (ej.: 15000.00) o quedar vacío' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF EXISTS (SELECT 1 FROM presupuestonivel WHERE fiNivel = p_fiNivel AND fiId <> IFNULL(p_fiId,0)) THEN
    SELECT 409 AS fiCodigo, 'Ya existe otro registro con ese nivel' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF IFNULL(p_fiId,0) > 0 AND NOT EXISTS (SELECT 1 FROM presupuestonivel WHERE fiId = p_fiId) THEN
    SELECT 404 AS fiCodigo, 'El nivel de aprobación no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  START TRANSACTION;
  IF IFNULL(p_fiId,0) > 0 THEN
    SELECT fcClaveMonto INTO v_clave FROM presupuestonivel WHERE fiId = p_fiId;
    IF v_clave IS NULL THEN SET v_clave = CONCAT('APROBACION_MONTO_NIVEL', p_fiNivel); END IF;
    UPDATE presupuestonivel SET fiNivel = p_fiNivel, fcNombre = TRIM(p_fcNombre),
           fiRolId = NULLIF(p_fiRolId,0), fiUsuarioId = NULLIF(p_fiUsuarioIdRef,0), fcClaveMonto = v_clave,
           fdModificado = NOW(), fiModificadoPor = p_fiUsuarioId
     WHERE fiId = p_fiId;
    SET v_id = p_fiId;
  ELSE
    SET v_clave = CONCAT('APROBACION_MONTO_NIVEL', p_fiNivel);
    INSERT INTO presupuestonivel (fiNivel, fcNombre, fiRolId, fiUsuarioId, fcClaveMonto, fiCreadoPor)
    VALUES (p_fiNivel, TRIM(p_fcNombre), NULLIF(p_fiRolId,0), NULLIF(p_fiUsuarioIdRef,0), v_clave, p_fiUsuarioId);
    SET v_id = LAST_INSERT_ID();
  END IF;

  INSERT INTO parametro (fcClave, fcValor, fcDescripcion, fiCreadoPor, fbActivo)
  VALUES (v_clave, v_monto,
          LEFT(CONCAT('Monto máximo (L) que aprueba el nivel ', p_fiNivel, ' de presupuestos (', TRIM(p_fcNombre), '). Vacío = sin límite definido'), 250),
          p_fiUsuarioId, 1)
  ON DUPLICATE KEY UPDATE fcValor = v_monto, fbActivo = 1, fdModificado = NOW(), fiModificadoPor = p_fiUsuarioId;
  COMMIT;
  SELECT 200 AS fiCodigo, 'Nivel de aprobación guardado correctamente' AS fcMensaje, 1 AS fbSucces,
         JSON_OBJECT('presupuestonivel', v_id) AS fjData;
END$$

CREATE PROCEDURE sp_catalogo_presupuestonivel_activar(IN p_fiId INT, IN p_fbActivo TINYINT, IN p_fiUsuarioId INT)
proc: BEGIN
  DECLARE v_nivel INT;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN ROLLBACK; SELECT 500 AS fiCodigo, 'Ocurrió un error al cambiar el estado del nivel' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; END;
  SELECT fiNivel INTO v_nivel FROM presupuestonivel WHERE fiId = p_fiId;
  IF v_nivel IS NULL THEN
    SELECT 404 AS fiCodigo, 'El nivel de aprobación no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  -- No dejar presupuestos pendientes sin quien los decida.
  IF IFNULL(p_fbActivo,0) = 0 AND EXISTS (SELECT 1 FROM ticketpresupuesto WHERE fbActivo = 1 AND fcEstado = 'PENDIENTE' AND fiNivelActual = v_nivel) THEN
    SELECT 409 AS fiCodigo, 'Hay presupuestos pendientes en este nivel; decídalos o escálelos antes de desactivarlo' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  START TRANSACTION;
  UPDATE presupuestonivel SET fbActivo = IF(IFNULL(p_fbActivo,0) = 1, 1, 0), fdModificado = NOW(), fiModificadoPor = p_fiUsuarioId
   WHERE fiId = p_fiId;
  COMMIT;
  SELECT 200 AS fiCodigo, IF(IFNULL(p_fbActivo,0) = 1, 'Nivel activado', 'Nivel desactivado') AS fcMensaje, 1 AS fbSucces,
         JSON_OBJECT('presupuestonivel', p_fiId) AS fjData;
END$$
DELIMITER ;
