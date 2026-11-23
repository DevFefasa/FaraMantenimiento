-- 142 (punto 17): etapa de adjunto COMPRA para la orden de venta/compra que sube Compras.
-- Recrea sp_adjunto_guardar aceptando SOLICITUD, ANTES, DESPUES, COTIZACION y COMPRA.
-- Callers: AdjuntoServicio.GuardarAsync → AdjuntoRepositorio → sp_adjunto_guardar.
-- Idempotente. No hay otra migración posterior a 117 que redefina sp_adjunto_guardar con COMPRA.

SET NAMES utf8mb4;

DROP PROCEDURE IF EXISTS sp_adjunto_guardar;

DELIMITER $$

CREATE PROCEDURE sp_adjunto_guardar(
  IN p_fcEntidad VARCHAR(50),
  IN p_fiEntidadId INT,
  IN p_fcEtapa VARCHAR(20),
  IN p_fcNombreOriginal VARCHAR(255),
  IN p_fcRuta VARCHAR(500),
  IN p_fcTipoMime VARCHAR(100),
  IN p_fiTamanoBytes BIGINT,
  IN p_fiUsuarioId INT
)
proc: BEGIN
  DECLARE v_id INT;
  DECLARE v_etapa VARCHAR(20);
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SELECT 500 AS fiCodigo, 'Ocurrió un error al guardar el adjunto' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
  END;

  SET v_etapa = UPPER(TRIM(IFNULL(p_fcEtapa,'')));
  IF TRIM(IFNULL(p_fcEntidad,'')) = '' OR p_fiEntidadId IS NULL OR p_fiEntidadId <= 0 THEN
    SELECT 400 AS fiCodigo, 'La entidad del adjunto es obligatoria' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF v_etapa NOT IN ('SOLICITUD','ANTES','DESPUES','COTIZACION','COMPRA') THEN
    SELECT 400 AS fiCodigo, 'La etapa debe ser SOLICITUD, ANTES, DESPUES, COTIZACION o COMPRA' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF TRIM(IFNULL(p_fcNombreOriginal,'')) = '' OR TRIM(IFNULL(p_fcRuta,'')) = '' THEN
    SELECT 400 AS fiCodigo, 'El nombre y la ruta del archivo son obligatorios' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  START TRANSACTION;
  INSERT INTO adjunto (fcEntidad, fiEntidadId, fcEtapa, fcNombreOriginal, fcRuta, fcTipoMime, fiTamanoBytes, fiCreadoPor, fbActivo)
  VALUES (UPPER(TRIM(p_fcEntidad)), p_fiEntidadId, v_etapa, TRIM(p_fcNombreOriginal), TRIM(p_fcRuta),
          NULLIF(TRIM(p_fcTipoMime),''), IFNULL(p_fiTamanoBytes,0), p_fiUsuarioId, 1);
  SET v_id = LAST_INSERT_ID();
  COMMIT;

  SELECT 201 AS fiCodigo, 'Adjunto guardado correctamente' AS fcMensaje, 1 AS fbSucces,
         JSON_OBJECT('adjunto', v_id) AS fjData;
END$$

DELIMITER ;
