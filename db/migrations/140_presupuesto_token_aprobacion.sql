-- 140 (puntos 17-18, etapa 2): tokens de un solo uso para aprobar/rechazar presupuesto desde el correo.
--  * parametro PRESUPUESTO_TOKEN_HORAS (default 72).
--  * presupuestotoken: token aleatorio ligado a presupuesto, nivel y aprobador; vence; un solo uso.
--  * sp_presupuesto_token_crear / obtener / consumir / invalidar.
--  * sp_ticket_presupuesto_aprobadores_listar también devuelve fiUsuarioId (para ligar el token).
-- Idempotente.

SET NAMES utf8mb4;

INSERT IGNORE INTO parametro (fcClave, fcValor, fcDescripcion, fbActivo) VALUES
  ('PRESUPUESTO_TOKEN_HORAS', '72', 'Horas de vigencia del enlace de aprobar/rechazar presupuesto desde el correo', 1);

CREATE TABLE IF NOT EXISTS presupuestotoken (
  fiId INT NOT NULL AUTO_INCREMENT,
  fiPresupuestoId INT NOT NULL,
  fiTicketId INT NOT NULL,
  fiNivel INT NOT NULL,
  fiUsuarioId INT NOT NULL COMMENT 'Aprobador al que se envió el enlace',
  fcToken VARCHAR(64) NOT NULL,
  fcAccion VARCHAR(20) NOT NULL COMMENT 'APROBAR o RECHAZAR',
  fdVence DATETIME NOT NULL,
  fbUsado TINYINT(1) NOT NULL DEFAULT 0,
  fdUsado DATETIME NULL,
  fdCreado DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  fiCreadoPor INT NULL,
  fbActivo TINYINT(1) NOT NULL DEFAULT 1,
  PRIMARY KEY (fiId),
  UNIQUE KEY uk_presupuestotoken_token (fcToken),
  KEY ix_presupuestotoken_presupuesto (fiPresupuestoId),
  KEY ix_presupuestotoken_ticket (fiTicketId),
  KEY ix_presupuestotoken_usuario (fiUsuarioId),
  CONSTRAINT fk_presupuestotoken_presupuesto FOREIGN KEY (fiPresupuestoId) REFERENCES ticketpresupuesto (fiId),
  CONSTRAINT fk_presupuestotoken_ticket FOREIGN KEY (fiTicketId) REFERENCES ticket (fiId),
  CONSTRAINT fk_presupuestotoken_usuario FOREIGN KEY (fiUsuarioId) REFERENCES usuario (fiId)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

DROP PROCEDURE IF EXISTS sp_presupuesto_token_crear;
DROP PROCEDURE IF EXISTS sp_presupuesto_token_obtener;
DROP PROCEDURE IF EXISTS sp_presupuesto_token_consumir;
DROP PROCEDURE IF EXISTS sp_presupuesto_token_invalidar;
DROP PROCEDURE IF EXISTS sp_ticket_presupuesto_aprobadores_listar;

DELIMITER $$

-- Crea (o renueva) el par APROBAR/RECHAZAR para un aprobador y nivel. Invalida tokens previos no usados del mismo par.
CREATE PROCEDURE sp_presupuesto_token_crear(
  IN p_fiPresupuestoId INT,
  IN p_fiTicketId INT,
  IN p_fiNivel INT,
  IN p_fiUsuarioId INT,
  IN p_fcTokenAprobar VARCHAR(64),
  IN p_fcTokenRechazar VARCHAR(64),
  IN p_fiCreadoPor INT
)
proc: BEGIN
  DECLARE v_horas INT DEFAULT 72;
  DECLARE v_vence DATETIME;
  DECLARE v_estado VARCHAR(20);
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SELECT 500 AS fiCodigo, 'Ocurrió un error al crear el enlace de aprobación' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
  END;

  IF TRIM(IFNULL(p_fcTokenAprobar,'')) = '' OR TRIM(IFNULL(p_fcTokenRechazar,'')) = '' THEN
    SELECT 400 AS fiCodigo, 'Los tokens son obligatorios' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF p_fiPresupuestoId IS NULL OR p_fiPresupuestoId <= 0 OR p_fiTicketId IS NULL OR p_fiTicketId <= 0
     OR p_fiNivel IS NULL OR p_fiNivel <= 0 OR p_fiUsuarioId IS NULL OR p_fiUsuarioId <= 0 THEN
    SELECT 400 AS fiCodigo, 'Datos incompletos para el enlace de aprobación' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM ticketpresupuesto WHERE fiId = p_fiPresupuestoId AND fiTicketId = p_fiTicketId AND fbActivo = 1) THEN
    SELECT 404 AS fiCodigo, 'El presupuesto no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM usuario WHERE fiId = p_fiUsuarioId AND fbActivo = 1) THEN
    SELECT 404 AS fiCodigo, 'El aprobador no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  SELECT fcEstado INTO v_estado FROM ticketpresupuesto WHERE fiId = p_fiPresupuestoId;
  IF v_estado <> 'PENDIENTE' THEN
    SELECT 409 AS fiCodigo, 'El presupuesto ya fue decidido' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  SELECT CAST(IFNULL(NULLIF(TRIM(fcValor),''),'72') AS UNSIGNED) INTO v_horas
    FROM parametro WHERE fcClave = 'PRESUPUESTO_TOKEN_HORAS' AND fbActivo = 1 LIMIT 1;
  IF v_horas IS NULL OR v_horas < 1 THEN SET v_horas = 72; END IF;
  SET v_vence = DATE_ADD(NOW(), INTERVAL v_horas HOUR);

  START TRANSACTION;
  UPDATE presupuestotoken
     SET fbActivo = 0
   WHERE fiPresupuestoId = p_fiPresupuestoId
     AND fiUsuarioId = p_fiUsuarioId
     AND fiNivel = p_fiNivel
     AND fbUsado = 0
     AND fbActivo = 1;

  INSERT INTO presupuestotoken (fiPresupuestoId, fiTicketId, fiNivel, fiUsuarioId, fcToken, fcAccion, fdVence, fiCreadoPor, fbActivo)
  VALUES
    (p_fiPresupuestoId, p_fiTicketId, p_fiNivel, p_fiUsuarioId, TRIM(p_fcTokenAprobar), 'APROBAR', v_vence, p_fiCreadoPor, 1),
    (p_fiPresupuestoId, p_fiTicketId, p_fiNivel, p_fiUsuarioId, TRIM(p_fcTokenRechazar), 'RECHAZAR', v_vence, p_fiCreadoPor, 1);
  COMMIT;

  SELECT 201 AS fiCodigo, 'Enlaces de aprobación creados' AS fcMensaje, 1 AS fbSucces,
         JSON_OBJECT('presupuesto', p_fiPresupuestoId, 'ticket', p_fiTicketId, 'nivel', p_fiNivel,
                     'usuario', p_fiUsuarioId, 'vence', DATE_FORMAT(v_vence, '%Y-%m-%dT%H:%i:%s')) AS fjData;
END$$

-- Consulta el token para la página de confirmación (no lo consume).
CREATE PROCEDURE sp_presupuesto_token_obtener(IN p_fcToken VARCHAR(64))
proc: BEGIN
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    SELECT 500 AS fiCodigo, 'Ocurrió un error al consultar el enlace' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
  END;

  IF TRIM(IFNULL(p_fcToken,'')) = '' THEN
    SELECT 400 AS fiCodigo, 'El enlace no es válido' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM presupuestotoken WHERE fcToken = TRIM(p_fcToken) AND fbActivo = 1) THEN
    SELECT 404 AS fiCodigo, 'El enlace no existe o ya no es válido' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;

  SELECT tk.fiId, tk.fiPresupuestoId, tk.fiTicketId, tk.fiNivel, tk.fiUsuarioId, tk.fcToken, tk.fcAccion,
         tk.fdVence, tk.fbUsado, tk.fdUsado, tk.fdCreado,
         CASE WHEN tk.fbUsado = 1 THEN 1 WHEN tk.fdVence < NOW() THEN 1 ELSE 0 END AS fbInvalido,
         CASE
           WHEN tk.fbUsado = 1 THEN 'USADO'
           WHEN tk.fdVence < NOW() THEN 'VENCIDO'
           WHEN p.fcEstado <> 'PENDIENTE' THEN 'DECIDIDO'
           WHEN IFNULL(p.fiNivelActual, 0) <> tk.fiNivel THEN 'NIVEL'
           ELSE 'OK'
         END AS fcEstadoToken,
         t.fcNumero AS fcTicketNumero, p.fnMonto, p.fcDescripcion AS fcPresupuestoDescripcion,
         p.fcEstado AS fcPresupuestoEstado, p.fiNivelActual,
         pn.fcNombre AS fcNivelNombre, u.fcNombre AS fcAprobadorNombre,
         COALESCE(NULLIF(TRIM(p.fcProveedorNombre),''), NULLIF(TRIM(t.fcProveedorSapNombre),'')) AS fcProveedorNombre
  FROM presupuestotoken tk
  INNER JOIN ticketpresupuesto p ON p.fiId = tk.fiPresupuestoId
  INNER JOIN ticket t ON t.fiId = tk.fiTicketId
  LEFT JOIN presupuestonivel pn ON pn.fiNivel = tk.fiNivel
  LEFT JOIN usuario u ON u.fiId = tk.fiUsuarioId
  WHERE tk.fcToken = TRIM(p_fcToken) AND tk.fbActivo = 1
  LIMIT 1;
END$$

-- Marca el token como usado (llamar después de DecidirPresupuesto exitoso).
CREATE PROCEDURE sp_presupuesto_token_consumir(
  IN p_fcToken VARCHAR(64),
  IN p_fiUsuarioId INT
)
proc: BEGIN
  DECLARE v_id INT;
  DECLARE v_usado TINYINT;
  DECLARE v_vence DATETIME;
  DECLARE v_usuario INT;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SELECT 500 AS fiCodigo, 'Ocurrió un error al usar el enlace' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
  END;

  SELECT fiId, fbUsado, fdVence, fiUsuarioId INTO v_id, v_usado, v_vence, v_usuario
    FROM presupuestotoken WHERE fcToken = TRIM(IFNULL(p_fcToken,'')) AND fbActivo = 1 LIMIT 1;

  IF v_id IS NULL THEN
    SELECT 404 AS fiCodigo, 'El enlace no existe o ya no es válido' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF v_usuario <> p_fiUsuarioId THEN
    SELECT 403 AS fiCodigo, 'Este enlace es para otro aprobador' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF v_usado = 1 THEN
    SELECT 409 AS fiCodigo, 'Este enlace ya fue utilizado' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF v_vence < NOW() THEN
    SELECT 409 AS fiCodigo, 'Este enlace ya venció' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  START TRANSACTION;
  UPDATE presupuestotoken SET fbUsado = 1, fdUsado = NOW() WHERE fiId = v_id;
  -- Invalida el par del mismo aprobador/nivel (el otro botón) y el resto del presupuesto.
  UPDATE presupuestotoken tk
     INNER JOIN presupuestotoken origen ON origen.fiId = v_id
     SET tk.fbActivo = 0
   WHERE tk.fiPresupuestoId = origen.fiPresupuestoId
     AND tk.fiId <> v_id
     AND tk.fbUsado = 0
     AND tk.fbActivo = 1;
  COMMIT;

  SELECT 200 AS fiCodigo, 'Enlace utilizado correctamente' AS fcMensaje, 1 AS fbSucces,
         JSON_OBJECT('presupuestotoken', v_id) AS fjData;
END$$

-- Invalida todos los tokens activos de un presupuesto (al decidir desde el sistema o escalar).
CREATE PROCEDURE sp_presupuesto_token_invalidar(
  IN p_fiPresupuestoId INT,
  IN p_fiUsuarioId INT
)
proc: BEGIN
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SELECT 500 AS fiCodigo, 'Ocurrió un error al invalidar los enlaces' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
  END;

  IF p_fiPresupuestoId IS NULL OR p_fiPresupuestoId <= 0 THEN
    SELECT 400 AS fiCodigo, 'Presupuesto inválido' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  START TRANSACTION;
  UPDATE presupuestotoken
     SET fbActivo = 0
   WHERE fiPresupuestoId = p_fiPresupuestoId AND fbUsado = 0 AND fbActivo = 1;
  COMMIT;

  SELECT 200 AS fiCodigo, 'Enlaces invalidados' AS fcMensaje, 1 AS fbSucces,
         JSON_OBJECT('presupuesto', p_fiPresupuestoId) AS fjData;
END$$

CREATE PROCEDURE sp_ticket_presupuesto_aprobadores_listar(IN p_fiNivel INT)
BEGIN
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('nivel', p_fiNivel) AS fjData;
  SELECT DISTINCT 'JEFATURA' AS fcGrupo, TRIM(u.fcCorreo) AS fcCorreo, u.fcNombre, u.fiId AS fiUsuarioId
    FROM presupuestonivel n
    JOIN usuario u ON u.fbActivo = 1 AND (u.fiId = n.fiUsuarioId OR (n.fiRolId IS NOT NULL AND u.fiRolId = n.fiRolId))
   WHERE n.fiNivel = p_fiNivel AND n.fbActivo = 1 AND TRIM(IFNULL(u.fcCorreo,'')) <> '';
END$$

DELIMITER ;
