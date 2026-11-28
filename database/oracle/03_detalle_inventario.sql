-- ITEM 3 - Detalle

CREATE OR REPLACE TRIGGER tr_validar_detalle BEFORE INSERT ON detalle_pedido FOR EACH ROW
DECLARE
    disponible NUMBER;
    vigente NUMBER;
    estado_actual VARCHAR2(15);
BEGIN
    SELECT estado INTO estado_actual FROM pedido WHERE id_pedido = :NEW.id_pedido FOR UPDATE;
    IF estado_actual <> 'ABIERTO' THEN
        RAISE_APPLICATION_ERROR(-20002,'Pedido cerrado');
    END IF;
    SELECT stock, precio INTO disponible, vigente FROM producto WHERE id_producto = :NEW.id_producto FOR UPDATE;
    IF disponible < :NEW.cantidad THEN
        RAISE_APPLICATION_ERROR(-20001,'Stock insuficiente producto '||:NEW.id_producto||' (disponible '||disponible||', pedido '||:NEW.cantidad||')');
    END IF;
    :NEW.precio_unitario := vigente;
END;

CREATE OR REPLACE TRIGGER tr_stock AFTER INSERT ON detalle_pedido FOR EACH ROW
BEGIN
    UPDATE producto SET stock = stock-:NEW.cantidad WHERE id_producto = :NEW.id_producto;
    INSERT INTO movimiento_inventario(id_producto, id_pedido, tipo, cantidad) VALUES (:NEW.id_producto, :NEW.id_pedido,'SALIDA', :NEW.cantidad);
END;

DECLARE
    v_pedido_id NUMBER;
BEGIN
    INSERT INTO pedido(id_cliente) VALUES (1)
    RETURNING id_pedido INTO v_pedido_id;
    DBMS_APPLICATION_INFO.SET_CLIENT_INFO(TO_CHAR(v_pedido_id));
END;

INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad) VALUES (TO_NUMBER(SYS_CONTEXT('USERENV', 'CLIENT_INFO')), 1, 2);

SELECT * FROM producto ORDER BY id_producto;
SELECT * FROM pedido ORDER BY id_pedido;
SELECT * FROM detalle_pedido ORDER BY id_detalle;
SELECT * FROM movimiento_inventario ORDER BY id_mov;
SELECT * FROM auditoria ORDER BY id_aud;

INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad, precio_unitario) VALUES (TO_NUMBER(SYS_CONTEXT('USERENV', 'CLIENT_INFO')), 2, 1, 1);

SELECT * FROM detalle_pedido ORDER BY id_detalle;

DECLARE
    correcto NUMBER;
BEGIN
    SELECT CASE WHEN ((SELECT stock FROM producto WHERE id_producto = 1) = 18
        AND (SELECT COUNT(*) FROM detalle_pedido WHERE id_producto = 1 AND precio_unitario = 50000 AND cantidad = 2) = 1
        AND (SELECT COUNT(*) FROM detalle_pedido WHERE id_producto = 2 AND precio_unitario = 25000) = 1
        AND (SELECT COUNT(*) FROM movimiento_inventario WHERE tipo = 'SALIDA') = 2
        AND (SELECT COUNT(*) FROM auditoria) = 5) THEN 1 ELSE 0 END INTO correcto FROM dual;
    IF correcto = 0 THEN
        RAISE_APPLICATION_ERROR(-20990, 'FALLO: precio impuesto y stock descontado');
    END IF;
    DBMS_OUTPUT.PUT_LINE('OK: precio impuesto y stock descontado');
END;

SAVEPOINT prueba_error;

BEGIN
    INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad) VALUES (TO_NUMBER(SYS_CONTEXT('USERENV', 'CLIENT_INFO')), 3, 99);
    RAISE_APPLICATION_ERROR(-20991, 'Se esperaba un error');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE <> -20001 THEN RAISE; END IF;
        DBMS_OUTPUT.PUT_LINE('OK: ' || SQLERRM);
END;

ROLLBACK TO SAVEPOINT prueba_error;
ROLLBACK;


-- Limpiar el identificador de prueba de esta sesion.
BEGIN
    DBMS_APPLICATION_INFO.SET_CLIENT_INFO(NULL);
END;
