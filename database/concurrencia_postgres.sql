-- Concurrencia: ejecutar cada paso por separado, nunca todo el archivo.
-- Dos sesiones independientes en el mismo entorno de pruebas, con los items 1 a 5 instalados.
-- No ejecutar otras operaciones de escritura durante esta prueba.
-- PostgreSQL: Tx: Auto, con BEGIN explicito. Aplique esta configuracion en ambas sesiones.
SET standard_conforming_strings = on;
SET search_path TO public;
SELECT pg_backend_pid() AS sesion;

-- 0. Preparacion: cualquiera de las sesiones. Solo una vez por prueba.
-- Se repone el stock de demostracion; la auditoria registra este ajuste.
BEGIN;
UPDATE producto SET stock = 5 WHERE id_producto = 3;
COMMIT;
SELECT nombre, stock FROM producto WHERE id_producto = 3;

-- 1. Juan: compra tres monitores. NO confirmar todavia.
BEGIN;
DO '
DECLARE
    v_pedido_id integer;
BEGIN
    INSERT INTO pedido(id_cliente) VALUES (1)
    RETURNING id_pedido INTO v_pedido_id;
    INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad)
    VALUES (v_pedido_id, 3, 3);
    RAISE NOTICE ''Pedido: %'', v_pedido_id;
END;
';
SELECT stock FROM producto WHERE id_producto = 3;

-- 2. Luis: ejecutar en la segunda sesion. Quedara esperando.
BEGIN;
DO '
DECLARE
    v_pedido_id integer;
BEGIN
    INSERT INTO pedido(id_cliente) VALUES (2)
    RETURNING id_pedido INTO v_pedido_id;
    INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad)
    VALUES (v_pedido_id, 3, 3);
    RAISE NOTICE ''Pedido: %'', v_pedido_id;
END;
';

-- 3. Juan: confirmar mientras Luis esta esperando.
COMMIT;
-- Luis debe recibir el error de stock insuficiente (P2001).

-- 4. Luis: tras recibir el error, revertir y comprar dos monitores.
ROLLBACK;
BEGIN;
DO '
DECLARE
    v_pedido_id integer;
BEGIN
    INSERT INTO pedido(id_cliente) VALUES (2)
    RETURNING id_pedido INTO v_pedido_id;
    INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad)
    VALUES (v_pedido_id, 3, 2);
    RAISE NOTICE ''Pedido: %'', v_pedido_id;
END;
';
COMMIT;

-- 5. Resultados finales (cualquiera de las sesiones).
SELECT nombre, stock FROM producto WHERE id_producto = 3;

-- Identificar los dos pedidos nuevos mediante los identificadores de los mensajes.
-- Pueden existir pedidos historicos de las pruebas anteriores.
SELECT p.id_pedido, c.nombre AS cliente, d.cantidad, p.total
FROM pedido p
JOIN cliente c ON c.id_cliente = p.id_cliente
JOIN detalle_pedido d ON d.id_pedido = p.id_pedido
WHERE d.id_producto = 3
ORDER BY p.id_pedido DESC;

SELECT * FROM movimiento_inventario WHERE id_producto = 3 ORDER BY id_mov DESC;
SELECT * FROM auditoria WHERE tabla = 'producto' AND id_registro = 3 ORDER BY id_aud DESC;
-- Esperado: stock 0; Juan 3 unidades (1800000); Luis 2 unidades (1200000).
