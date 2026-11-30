-- 151: rol "Montacargas" para operadores que solo llenan el formulario de montacargas
-- (inspección, anomalías, gas, traslados). No ve tickets, dashboard ni catálogos.
-- Idempotente.
SET NAMES utf8mb4;

INSERT INTO rol (fcCodigo, fcNombre, fcDescripcion, fbActivo)
SELECT 'MONTACARGAS', 'Montacargas', 'Solo el módulo de montacargas (llenar registros)', 1
FROM DUAL
WHERE NOT EXISTS (SELECT 1 FROM rol WHERE fcCodigo = 'MONTACARGAS');

INSERT INTO rolpermiso (fiRolId, fiPantallaId)
SELECT r.fiId, p.fiId
FROM rol r
CROSS JOIN pantalla p
WHERE r.fcCodigo = 'MONTACARGAS' AND p.fcCodigo = 'MONTACARGAS'
  AND NOT EXISTS (SELECT 1 FROM rolpermiso rp WHERE rp.fiRolId = r.fiId AND rp.fiPantallaId = p.fiId);
