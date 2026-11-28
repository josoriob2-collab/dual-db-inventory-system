SET standard_conforming_strings = on;
SET search_path TO public;

SELECT 'ITEM 3 - Detalle' AS etapa;

CREATE OR REPLACE FUNCTION validar_detalle() RETURNS trigger LANGUAGE plpgsql AS '
DECLARE
    disponible integer;
    vigente numeric;
    estado_actual varchar;
BEGIN
    SELECT estado INTO STRICT estado_actual FROM pedido WHERE id_pedido = NEW.id_pedido FOR UPDATE;
    IF estado_actual <> ''ABIERTO'' THEN
        RAISE EXCEPTION ''Pedido cerrado'' USING ERRCODE = ''P2002'';
    END IF;
    SELECT stock, precio INTO STRICT disponible, vigente FROM producto WHERE id_producto = NEW.id_producto FOR UPDATE;
    IF disponible < NEW.cantidad THEN
        RAISE EXCEPTION ''Stock insuficiente producto % (disponible %, pedido %)'', NEW.id_producto, disponible, NEW.cantidad USING ERRCODE = ''P2001'';
    END IF;
    NEW.precio_unitario := vigente; RETURN NEW;
END;
';
CREATE TRIGGER tr_validar_detalle BEFORE INSERT ON detalle_pedido FOR EACH ROW EXECUTE FUNCTION validar_detalle();
CREATE OR REPLACE FUNCTION descontar_stock() RETURNS trigger LANGUAGE plpgsql AS '
BEGIN
    UPDATE producto SET stock = stock-NEW.cantidad WHERE id_producto = NEW.id_producto;
    INSERT INTO movimiento_inventario(id_producto, id_pedido, tipo, cantidad) VALUES (NEW.id_producto, NEW.id_pedido,''SALIDA'', NEW.cantidad);
    RETURN NULL;
END;
';
CREATE TRIGGER tr_stock AFTER INSERT ON detalle_pedido FOR EACH ROW EXECUTE FUNCTION descontar_stock();

BEGIN;

INSERT INTO pedido(id_cliente) VALUES (1);

INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad) VALUES (currval(pg_get_serial_sequence('pedido', 'id_pedido')), 1, 2);

SELECT * FROM producto ORDER BY id_producto;
SELECT * FROM pedido ORDER BY id_pedido;
SELECT * FROM detalle_pedido ORDER BY id_detalle;
SELECT * FROM movimiento_inventario ORDER BY id_mov;
SELECT * FROM auditoria ORDER BY id_aud;

INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad, precio_unitario) VALUES (currval(pg_get_serial_sequence('pedido', 'id_pedido')), 2, 1, 1);

SELECT * FROM detalle_pedido ORDER BY id_detalle;

DO '
BEGIN
    IF NOT ((SELECT stock FROM producto WHERE id_producto = 1) = 18
        AND (SELECT COUNT(*) FROM detalle_pedido WHERE id_producto = 1 AND precio_unitario = 50000 AND cantidad = 2) = 1
        AND (SELECT COUNT(*) FROM detalle_pedido WHERE id_producto = 2 AND precio_unitario = 25000) = 1
        AND (SELECT COUNT(*) FROM movimiento_inventario WHERE tipo = ''SALIDA'') = 2
        AND (SELECT COUNT(*) FROM auditoria) = 5) THEN
        RAISE EXCEPTION ''FALLO: precio impuesto y stock descontado'';
    END IF;
    RAISE NOTICE ''OK: precio impuesto y stock descontado'';
END;
';

SAVEPOINT prueba_error;

DO '
BEGIN
    BEGIN
        INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad) VALUES (currval(pg_get_serial_sequence(''pedido'', ''id_pedido'')), 3, 99);
        RAISE EXCEPTION ''FALLO: se esperaba error de negocio'';
    EXCEPTION WHEN SQLSTATE ''P2001'' THEN
        RAISE NOTICE ''OK: error de negocio esperado (P2001)'';
    END;
END;
';
ROLLBACK TO SAVEPOINT prueba_error;
ROLLBACK;
