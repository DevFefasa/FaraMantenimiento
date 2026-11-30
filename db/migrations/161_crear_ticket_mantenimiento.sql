-- 161: Mantenimiento, Jefatura y Gerencia también pueden crear tickets (Alejandro, Pedro, Carlos Euceda y Luis).
-- Solo agrega el permiso TICKET_CREAR a esos tres roles, y solo la primera vez: si después se quita en Seguridad, repetirla no lo devuelve.
-- Requiere la 159. Idempotente.
SET NAMES utf8mb4;

INSERT IGNORE INTO rolpermiso (fiRolId, fiPantallaId, fiCreadoPor)
SELECT r.fiId, p.fiId, 1
FROM rol r
JOIN pantalla p ON p.fcCodigo = 'TICKET_CREAR'
WHERE r.fcCodigo IN ('MANTENIMIENTO', 'JEFATURA', 'GERENCIA')
  AND NOT EXISTS (SELECT 1 FROM migracion WHERE fiNumero = 161);

CALL sp_migracion_registrar(161, '161_crear_ticket_mantenimiento');
