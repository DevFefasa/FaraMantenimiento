-- 137 (reunión 2026-11-19 / confirmación 2026-11-23):
--  * Prioridad queda en 3 niveles: se desactiva "Crítica" (no se borra: los tickets viejos la conservan).
--  * Técnicos internos reales: Pedro y Alejandro (enlazados a su usuario). Se desactivan los de prueba.
-- Idempotente.

SET NAMES utf8mb4;

UPDATE prioridad SET fbActivo = 0, fdModificado = NOW()
 WHERE fcNombre = 'Crítica' AND fbActivo = 1;

INSERT IGNORE INTO tecnico (fcCodigo, fcNombre, fiUsuarioId, fbActivo)
SELECT 'TEC-PEDRO', 'Pedro', u.fiId, 1 FROM usuario u WHERE u.fcUsuario = 'pedro';

INSERT IGNORE INTO tecnico (fcCodigo, fcNombre, fiUsuarioId, fbActivo)
SELECT 'TEC-ALEJANDRO', 'Alejandro', u.fiId, 1 FROM usuario u WHERE u.fcUsuario = 'alejandro';

UPDATE tecnico SET fbActivo = 0, fdModificado = NOW()
 WHERE fcCodigo IN ('TEC_PRUEBA', 'TEC-01', 'TEC-02') AND fbActivo = 1;
