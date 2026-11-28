SET standard_conforming_strings = on;
SET search_path TO public;

SELECT 'ITEM 4 - Total y pedido cerrado' AS etapa;

CREATE OR REPLACE FUNCTION total_pedido() RETURNS trigger LANGUAGE plpgsql AS '
BEGIN
    IF TG_OP = ''INSERT'' THEN
        UPDATE pedido SET total = total+NEW.cantidad*NEW.precio_unitario WHERE id_pedido = NEW.id_pedido;
    ELSE
        UPDATE pedido SET total = total-OLD.cantidad*OLD.precio_unitario WHERE id_pedido = OLD.id_pedido;
    END IF;
    RETURN NULL;
END;
';
CREATE TRIGGER tr_total AFTER INSERT OR DELETE ON detalle_pedido FOR EACH ROW EXECUTE FUNCTION total_pedido();
CREATE OR REPLACE FUNCTION proteger_pedido() RETURNS trigger LANGUAGE plpgsql AS '
BEGIN
    IF TG_OP = ''INSERT'' THEN
        IF NEW.total <> 0 OR NEW.estado <> ''ABIERTO'' THEN
            RAISE EXCEPTION ''Pedido nuevo debe iniciar abierto y en cero'';
        END IF;
        RETURN NEW;
    END IF;
    IF TG_OP = ''UPDATE'' AND NEW.total <> OLD.total AND pg_trigger_depth() = 1 THEN
     RAISE EXCEPTION ''El total es automatico'' USING ERRCODE = ''P2004'';
    END IF;
    IF OLD.estado <> ''ABIERTO'' THEN
        RAISE EXCEPTION ''Pedido cerrado'' USING ERRCODE = ''P2002'';
    END IF;
    IF TG_OP = ''DELETE'' THEN
        RAISE EXCEPTION ''No se elimina la cabecera; gestione sus detalles'';
    END IF;
    RETURN NEW;
END;
';
CREATE TRIGGER tr_pedido_cerrado BEFORE INSERT OR UPDATE OR DELETE ON pedido FOR EACH ROW EXECUTE FUNCTION proteger_pedido();
CREATE OR REPLACE FUNCTION proteger_detalle() RETURNS trigger LANGUAGE plpgsql AS '
DECLARE
    e varchar;
BEGIN
    IF TG_OP = ''UPDATE'' THEN
        RAISE EXCEPTION ''Detalle inmutable: elimine y vuelva a insertar'';
    END IF;
    SELECT estado INTO STRICT e FROM pedido WHERE id_pedido = OLD.id_pedido FOR UPDATE;
    IF e <> ''ABIERTO'' THEN
        RAISE EXCEPTION ''Pedido cerrado'' USING ERRCODE = ''P2002'';
    END IF;
    UPDATE producto SET stock = stock+OLD.cantidad WHERE id_producto = OLD.id_producto;
    INSERT INTO movimiento_inventario(id_producto, id_pedido, tipo, cantidad) VALUES(OLD.id_producto, OLD.id_pedido,''ENTRADA'', OLD.cantidad);
    RETURN OLD;
END;
';
CREATE TRIGGER tr_proteger_detalle BEFORE UPDATE OR DELETE ON detalle_pedido FOR EACH ROW EXECUTE FUNCTION proteger_detalle();

BEGIN;

INSERT INTO pedido(id_cliente) VALUES (1);

INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad) VALUES (currval(pg_get_serial_sequence('pedido', 'id_pedido')), 1, 2);

INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad) VALUES (currval(pg_get_serial_sequence('pedido', 'id_pedido')), 2, 3);

SELECT * FROM pedido;

DO '
BEGIN
    IF NOT ((SELECT COUNT(*) FROM pedido WHERE total = 175000) = 1) THEN
        RAISE EXCEPTION ''FALLO: total de dos lineas'';
    END IF;
    RAISE NOTICE ''OK: total de dos lineas'';
END;
';

DELETE FROM detalle_pedido WHERE id_pedido = currval(pg_get_serial_sequence('pedido', 'id_pedido')) AND id_producto = 2;
DO '
BEGIN
    IF NOT ((SELECT COUNT(*) FROM pedido WHERE total = 100000) = 1
        AND (SELECT stock FROM producto WHERE id_producto = 2) = 30) THEN
        RAISE EXCEPTION ''FALLO: total y devolucion al eliminar'';
    END IF;
    RAISE NOTICE ''OK: total y devolucion al eliminar'';
END;
';

SELECT * FROM pedido;
DO '
BEGIN
    BEGIN
        UPDATE pedido SET total = 1 WHERE estado = ''ABIERTO'';
        RAISE EXCEPTION ''Se esperaba rechazo del total'';
    EXCEPTION WHEN SQLSTATE ''P2004'' THEN
        RAISE NOTICE ''OK: total manual rechazado'';
    END;
END;
';

UPDATE pedido SET estado = 'ENTREGADO' WHERE id_pedido = currval(pg_get_serial_sequence('pedido', 'id_pedido'));
SAVEPOINT cerrado;

DO '
BEGIN
    BEGIN
        UPDATE pedido SET estado = ''CANCELADO'' WHERE id_pedido = currval(pg_get_serial_sequence(''pedido'', ''id_pedido''));
        RAISE EXCEPTION ''FALLO: se esperaba error de negocio'';
    EXCEPTION WHEN SQLSTATE ''P2002'' THEN
        RAISE NOTICE ''OK: error de negocio esperado (P2002)'';
    END;
END;
';
ROLLBACK TO SAVEPOINT cerrado;

DO '
DECLARE
    id_cerrado integer;
BEGIN
    SELECT id_pedido INTO STRICT id_cerrado FROM pedido WHERE estado = ''ENTREGADO'';
    BEGIN
        INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad)
        VALUES (id_cerrado, 1, 1);
        RAISE EXCEPTION ''Se esperaba rechazo de pedido cerrado'';
    EXCEPTION WHEN SQLSTATE ''P2002'' THEN
        RAISE NOTICE ''OK: insertar detalle en pedido cerrado rechazado'';
    END;
    BEGIN
        DELETE FROM detalle_pedido WHERE id_pedido = id_cerrado;
        RAISE EXCEPTION ''Se esperaba rechazo de borrado'';
    EXCEPTION WHEN SQLSTATE ''P2002'' THEN
        RAISE NOTICE ''OK: eliminar detalle de pedido cerrado rechazado'';
    END;
END;
';

ROLLBACK;
