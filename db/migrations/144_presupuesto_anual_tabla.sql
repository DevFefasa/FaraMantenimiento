-- 144_presupuesto_anual_tabla.sql
-- Callers: CatalogosController tipo=presupuestosanuales; CatalogoRepositorio/Servicio (métodos PresupuestoAnual*)
-- API: sp_catalogo_presupuestoanual_listar|obtener|guardar|activar
-- Schema: presupuestoanual (fiAnio, fiSucursalId, fiCategoriaId, fnMontoAprobado LPS)
-- User: "Punto 19: presupuesto anual por sucursal y categoría... Migraciones: usa solo 144 a 149."
-- Aplicar: docker exec -i MariaLocal sh -c 'mariadb -uroot -p"$MARIADB_ROOT_PASSWORD" faramantenimiento' < db/migrations/144_presupuesto_anual_tabla.sql
-- Confirm: Glob db/migrations/144*.sql vacío; Grep presupuestoanual sin coincidencias previas.
-- Idempotente.

SET NAMES utf8mb4;

CREATE TABLE IF NOT EXISTS presupuestoanual (
  fiId INT NOT NULL AUTO_INCREMENT,
  fiAnio INT NOT NULL,
  fiSucursalId INT NOT NULL,
  fiCategoriaId INT NOT NULL,
  fnMontoAprobado DECIMAL(14,2) NOT NULL DEFAULT 0.00,
  fdCreado DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  fiCreadoPor INT NULL,
  fdModificado DATETIME NULL,
  fiModificadoPor INT NULL,
  fbActivo TINYINT(1) NOT NULL DEFAULT 1,
  PRIMARY KEY (fiId),
  UNIQUE KEY uk_presupuestoanual_anio_suc_cat (fiAnio, fiSucursalId, fiCategoriaId),
  KEY ix_presupuestoanual_anio (fiAnio),
  KEY ix_presupuestoanual_sucursal (fiSucursalId),
  KEY ix_presupuestoanual_categoria (fiCategoriaId),
  KEY ix_presupuestoanual_activo (fbActivo),
  CONSTRAINT fk_presupuestoanual_sucursal FOREIGN KEY (fiSucursalId) REFERENCES sucursal (fiId),
  CONSTRAINT fk_presupuestoanual_categoria FOREIGN KEY (fiCategoriaId) REFERENCES categoria (fiId)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

INSERT IGNORE INTO parametro (fcClave, fcValor, fcDescripcion, fbActivo) VALUES
  ('PRESUPUESTO_SEMAFORO_AMARILLO', '70', 'Porcentaje de consumo anual a partir del cual el semáforo es amarillo', 1),
  ('PRESUPUESTO_SEMAFORO_ROJO', '90', 'Porcentaje de consumo anual a partir del cual el semáforo es rojo', 1);

DROP PROCEDURE IF EXISTS sp_catalogo_presupuestoanual_listar;
DROP PROCEDURE IF EXISTS sp_catalogo_presupuestoanual_obtener;
DROP PROCEDURE IF EXISTS sp_catalogo_presupuestoanual_guardar;
DROP PROCEDURE IF EXISTS sp_catalogo_presupuestoanual_activar;
DELIMITER $$

CREATE PROCEDURE sp_catalogo_presupuestoanual_listar(
  IN p_fbSoloActivos TINYINT,
  IN p_fiAnio INT,
  IN p_fiSucursalId INT,
  IN p_fiCategoriaId INT
)
BEGIN
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, NULL AS fjData;
  SELECT
    p.fiId, p.fiAnio, p.fiSucursalId, s.fcCodigo AS fcSucursalCodigo, s.fcNombre AS fcSucursalNombre,
    p.fiCategoriaId, c.fcCodigo AS fcCategoriaCodigo, c.fcNombre AS fcCategoriaNombre,
    p.fnMontoAprobado, p.fbActivo, p.fdCreado, p.fdModificado
  FROM presupuestoanual p
  INNER JOIN sucursal s ON s.fiId = p.fiSucursalId
  INNER JOIN categoria c ON c.fiId = p.fiCategoriaId
  WHERE (IFNULL(p_fbSoloActivos, 1) = 0 OR p.fbActivo = 1)
    AND (p_fiAnio IS NULL OR p_fiAnio <= 0 OR p.fiAnio = p_fiAnio)
    AND (p_fiSucursalId IS NULL OR p_fiSucursalId <= 0 OR p.fiSucursalId = p_fiSucursalId)
    AND (p_fiCategoriaId IS NULL OR p_fiCategoriaId <= 0 OR p.fiCategoriaId = p_fiCategoriaId)
  ORDER BY p.fiAnio DESC, s.fcNombre, c.fcNombre;
END$$

CREATE PROCEDURE sp_catalogo_presupuestoanual_obtener(IN p_fiId INT)
proc: BEGIN
  IF p_fiId IS NULL OR p_fiId <= 0 OR NOT EXISTS (SELECT 1 FROM presupuestoanual WHERE fiId = p_fiId) THEN
    SELECT 404 AS fiCodigo, 'El presupuesto anual no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;
  SELECT 200 AS fiCodigo, 'OK' AS fcMensaje, 1 AS fbSucces, JSON_OBJECT('presupuestoanual', p_fiId) AS fjData;
  SELECT
    p.fiId, p.fiAnio, p.fiSucursalId, s.fcCodigo AS fcSucursalCodigo, s.fcNombre AS fcSucursalNombre,
    p.fiCategoriaId, c.fcCodigo AS fcCategoriaCodigo, c.fcNombre AS fcCategoriaNombre,
    p.fnMontoAprobado, p.fbActivo, p.fdCreado, p.fiCreadoPor, p.fdModificado, p.fiModificadoPor
  FROM presupuestoanual p
  INNER JOIN sucursal s ON s.fiId = p.fiSucursalId
  INNER JOIN categoria c ON c.fiId = p.fiCategoriaId
  WHERE p.fiId = p_fiId;
END$$

CREATE PROCEDURE sp_catalogo_presupuestoanual_guardar(
  IN p_fiId INT,
  IN p_fiAnio INT,
  IN p_fiSucursalId INT,
  IN p_fiCategoriaId INT,
  IN p_fnMontoAprobado DECIMAL(14,2),
  IN p_fiUsuarioId INT
)
proc: BEGIN
  DECLARE v_id INT;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SELECT 500 AS fiCodigo, 'Ocurrió un error al guardar el presupuesto anual' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
  END;

  IF p_fiAnio IS NULL OR p_fiAnio < 2000 OR p_fiAnio > 2100 THEN
    SELECT 400 AS fiCodigo, 'Indique un año válido' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF p_fiSucursalId IS NULL OR p_fiSucursalId <= 0 OR NOT EXISTS (SELECT 1 FROM sucursal WHERE fiId = p_fiSucursalId AND fbActivo = 1) THEN
    SELECT 400 AS fiCodigo, 'Seleccione una sucursal válida' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF p_fiCategoriaId IS NULL OR p_fiCategoriaId <= 0 OR NOT EXISTS (SELECT 1 FROM categoria WHERE fiId = p_fiCategoriaId AND fbActivo = 1) THEN
    SELECT 400 AS fiCodigo, 'Seleccione una categoría válida' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;
  IF p_fnMontoAprobado IS NULL OR p_fnMontoAprobado < 0 THEN
    SELECT 400 AS fiCodigo, 'El monto aprobado debe ser cero o mayor' AS fcMensaje, 0 AS fbSucces, NULL AS fjData; LEAVE proc;
  END IF;

  START TRANSACTION;
  IF p_fiId IS NULL OR p_fiId <= 0 THEN
    IF EXISTS (
      SELECT 1 FROM presupuestoanual
      WHERE fiAnio = p_fiAnio AND fiSucursalId = p_fiSucursalId AND fiCategoriaId = p_fiCategoriaId
    ) THEN
      ROLLBACK;
      SELECT 409 AS fiCodigo, 'Ya existe un presupuesto para ese año, sucursal y categoría' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
      LEAVE proc;
    END IF;
    INSERT INTO presupuestoanual (fiAnio, fiSucursalId, fiCategoriaId, fnMontoAprobado, fiCreadoPor, fbActivo)
    VALUES (p_fiAnio, p_fiSucursalId, p_fiCategoriaId, p_fnMontoAprobado, p_fiUsuarioId, 1);
    SET v_id = LAST_INSERT_ID();
    COMMIT;
    SELECT 201 AS fiCodigo, 'Presupuesto anual creado correctamente' AS fcMensaje, 1 AS fbSucces,
           JSON_OBJECT('presupuestoanual', v_id) AS fjData;
  ELSE
    IF NOT EXISTS (SELECT 1 FROM presupuestoanual WHERE fiId = p_fiId) THEN
      ROLLBACK;
      SELECT 404 AS fiCodigo, 'El presupuesto anual no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
      LEAVE proc;
    END IF;
    IF EXISTS (
      SELECT 1 FROM presupuestoanual
      WHERE fiAnio = p_fiAnio AND fiSucursalId = p_fiSucursalId AND fiCategoriaId = p_fiCategoriaId AND fiId <> p_fiId
    ) THEN
      ROLLBACK;
      SELECT 409 AS fiCodigo, 'Ya existe un presupuesto para ese año, sucursal y categoría' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
      LEAVE proc;
    END IF;
    UPDATE presupuestoanual
    SET fiAnio = p_fiAnio,
        fiSucursalId = p_fiSucursalId,
        fiCategoriaId = p_fiCategoriaId,
        fnMontoAprobado = p_fnMontoAprobado,
        fdModificado = NOW(),
        fiModificadoPor = p_fiUsuarioId
    WHERE fiId = p_fiId;
    SET v_id = p_fiId;
    COMMIT;
    SELECT 200 AS fiCodigo, 'Presupuesto anual guardado correctamente' AS fcMensaje, 1 AS fbSucces,
           JSON_OBJECT('presupuestoanual', v_id) AS fjData;
  END IF;
END$$

CREATE PROCEDURE sp_catalogo_presupuestoanual_activar(IN p_fiId INT, IN p_fbActivo TINYINT, IN p_fiUsuarioId INT)
proc: BEGIN
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SELECT 500 AS fiCodigo, 'Ocurrió un error al actualizar el presupuesto anual' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
  END;
  IF p_fiId IS NULL OR p_fiId <= 0 OR NOT EXISTS (SELECT 1 FROM presupuestoanual WHERE fiId = p_fiId) THEN
    SELECT 404 AS fiCodigo, 'El presupuesto anual no existe' AS fcMensaje, 0 AS fbSucces, NULL AS fjData;
    LEAVE proc;
  END IF;
  START TRANSACTION;
  UPDATE presupuestoanual
  SET fbActivo = IF(IFNULL(p_fbActivo,0)=1,1,0), fdModificado = NOW(), fiModificadoPor = p_fiUsuarioId
  WHERE fiId = p_fiId;
  COMMIT;
  SELECT 200 AS fiCodigo,
         IF(IFNULL(p_fbActivo,0)=1,'Presupuesto anual activado correctamente','Presupuesto anual desactivado correctamente') AS fcMensaje,
         1 AS fbSucces, JSON_OBJECT('presupuestoanual', p_fiId) AS fjData;
END$$

DELIMITER ;
