-- 169: el equipo de mantenimiento (roles MANTENIMIENTO y JEFATURA) ve todos los tickets (petición 2026-12-14).
-- Revierte la parte de la 99 que les quitó TICKET_TODOS. En la lista se resaltan los asignados a cada uno.
-- Idempotente.
SET NAMES utf8mb4;

INSERT INTO rolpermiso (fiRolId, fiPantallaId)
SELECT r.fiId, p.fiId
FROM rol r
JOIN pantalla p ON p.fcCodigo = 'TICKET_TODOS'
WHERE r.fcCodigo IN ('MANTENIMIENTO', 'JEFATURA')
  AND NOT EXISTS (SELECT 1 FROM rolpermiso rp WHERE rp.fiRolId = r.fiId AND rp.fiPantallaId = p.fiId);

CALL sp_migracion_registrar(169, '169_ticket_todos_mantenimiento');
