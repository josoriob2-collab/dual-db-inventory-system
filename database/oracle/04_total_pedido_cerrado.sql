-- ITEM 4 - Total y pedido cerrado

-- Estado privado por sesión; se restablece incluso ante errores.
CREATE OR REPLACE PACKAGE control_total AS
    FUNCTION ajuste_activo RETURN BOOLEAN;
    PROCEDURE ajustar(p_id NUMBER, p_delta NUMBER);
END control_total;

CREATE OR REPLACE PACKAGE BODY control_total AS
    ajustando BOOLEAN := FALSE;
    FUNCTION ajuste_activo RETURN BOOLEAN IS
    BEGIN
           RETURN ajustando;
    END;
    PROCEDURE ajustar(p_id NUMBER, p_delta NUMBER) IS
    BEGIN
        ajustando := TRUE;
        UPDATE pedido SET total = total + p_delta WHERE id_pedido = p_id;
        ajustando := FALSE;
    EXCEPTION
        WHEN OTHERS THEN
            ajustando := FALSE;
               RAISE;
    END;
END control_total;

CREATE OR REPLACE TRIGGER tr_total AFTER INSERT OR DELETE ON detalle_pedido FOR EACH ROW
BEGIN
    IF INSERTING THEN
        control_total.ajustar(:NEW.id_pedido, :NEW.cantidad * :NEW.precio_unitario);
    ELSE
        control_total.ajustar(:OLD.id_pedido, -:OLD.cantidad * :OLD.precio_unitario);
    END IF;
END;

CREATE OR REPLACE TRIGGER tr_pedido_cerrado BEFORE INSERT OR UPDATE OR DELETE ON pedido FOR EACH ROW
BEGIN
    IF INSERTING THEN
        IF :NEW.total <> 0 OR :NEW.estado <> 'ABIERTO' THEN
            RAISE_APPLICATION_ERROR(-20004, 'Pedido nuevo debe iniciar abierto y en cero');
        END IF;
        RETURN;
    END IF;
    IF UPDATING AND :NEW.total <> :OLD.total AND NOT control_total.ajuste_activo THEN
     RAISE_APPLICATION_ERROR(-20004, 'El total es automatico');
    END IF;
    IF :OLD.estado <> 'ABIERTO' THEN
        RAISE_APPLICATION_ERROR(-20002,'Pedido cerrado');
    END IF;
    IF DELETING THEN
        RAISE_APPLICATION_ERROR(-20003,'No se elimina la cabecera');
    END IF;
END;

CREATE OR REPLACE TRIGGER tr_proteger_detalle BEFORE UPDATE OR DELETE ON detalle_pedido FOR EACH ROW
DECLARE
    e VARCHAR2(15);
BEGIN
    IF UPDATING THEN
        RAISE_APPLICATION_ERROR(-20003,'Detalle inmutable: elimine y vuelva a insertar');
    END IF;
    SELECT estado INTO e FROM pedido WHERE id_pedido = :OLD.id_pedido FOR UPDATE;
    IF e <> 'ABIERTO' THEN
        RAISE_APPLICATION_ERROR(-20002,'Pedido cerrado');
    END IF;
    UPDATE producto SET stock = stock+:OLD.cantidad WHERE id_producto = :OLD.id_producto;
    INSERT INTO movimiento_inventario(id_producto, id_pedido, tipo, cantidad) VALUES(:OLD.id_producto, :OLD.id_pedido,'ENTRADA', :OLD.cantidad);
END;

DECLARE
    v_pedido_id NUMBER;
BEGIN
    INSERT INTO pedido(id_cliente) VALUES (1)
    RETURNING id_pedido INTO v_pedido_id;
    DBMS_APPLICATION_INFO.SET_CLIENT_INFO(TO_CHAR(v_pedido_id));
END;

INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad) VALUES (TO_NUMBER(SYS_CONTEXT('USERENV', 'CLIENT_INFO')), 1, 2);

INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad) VALUES (TO_NUMBER(SYS_CONTEXT('USERENV', 'CLIENT_INFO')), 2, 3);

SELECT * FROM pedido;

DECLARE
    correcto NUMBER;
BEGIN
    SELECT CASE WHEN ((SELECT COUNT(*) FROM pedido WHERE total = 175000) = 1) THEN 1 ELSE 0 END INTO correcto FROM dual;
    IF correcto = 0 THEN
        RAISE_APPLICATION_ERROR(-20990, 'FALLO: total de dos lineas');
    END IF;
    DBMS_OUTPUT.PUT_LINE('OK: total de dos lineas');
END;

DELETE FROM detalle_pedido WHERE id_pedido = TO_NUMBER(SYS_CONTEXT('USERENV', 'CLIENT_INFO')) AND id_producto = 2;
DECLARE
    correcto NUMBER;
BEGIN
    SELECT CASE WHEN ((SELECT COUNT(*) FROM pedido WHERE total = 100000) = 1
        AND (SELECT stock FROM producto WHERE id_producto = 2) = 30) THEN 1 ELSE 0 END INTO correcto FROM dual;
    IF correcto = 0 THEN
        RAISE_APPLICATION_ERROR(-20990, 'FALLO: total y devolucion al eliminar');
    END IF;
    DBMS_OUTPUT.PUT_LINE('OK: total y devolucion al eliminar');
END;

SELECT * FROM pedido;
BEGIN
    UPDATE pedido SET total = 1 WHERE id_pedido = TO_NUMBER(SYS_CONTEXT('USERENV', 'CLIENT_INFO'));
    RAISE_APPLICATION_ERROR(-20991, 'Se esperaba rechazo del total');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE <> -20004 THEN RAISE; END IF;
        DBMS_OUTPUT.PUT_LINE('OK: total manual rechazado');
END;

UPDATE pedido SET estado = 'ENTREGADO' WHERE id_pedido = TO_NUMBER(SYS_CONTEXT('USERENV', 'CLIENT_INFO'));
SAVEPOINT cerrado;

BEGIN
    UPDATE pedido SET estado = 'CANCELADO' WHERE id_pedido = TO_NUMBER(SYS_CONTEXT('USERENV', 'CLIENT_INFO'));
    RAISE_APPLICATION_ERROR(-20991, 'Se esperaba un error');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE <> -20002 THEN RAISE; END IF;
        DBMS_OUTPUT.PUT_LINE('OK: ' || SQLERRM);
END;

ROLLBACK TO SAVEPOINT cerrado;

BEGIN
    INSERT INTO detalle_pedido(id_pedido, id_producto, cantidad)
    VALUES (TO_NUMBER(SYS_CONTEXT('USERENV', 'CLIENT_INFO')), 1, 1);
    RAISE_APPLICATION_ERROR(-20991, 'Se esperaba rechazo de pedido cerrado');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE <> -20002 THEN RAISE; END IF;
        DBMS_OUTPUT.PUT_LINE('OK: insertar detalle en pedido cerrado rechazado');
END;

BEGIN
    DELETE FROM detalle_pedido WHERE id_pedido = TO_NUMBER(SYS_CONTEXT('USERENV', 'CLIENT_INFO'));
    RAISE_APPLICATION_ERROR(-20991, 'Se esperaba rechazo de borrado');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE <> -20002 THEN RAISE; END IF;
        DBMS_OUTPUT.PUT_LINE('OK: eliminar detalle de pedido cerrado rechazado');
END;

ROLLBACK;


-- Limpiar el identificador de prueba de esta sesion.
BEGIN
    DBMS_APPLICATION_INFO.SET_CLIENT_INFO(NULL);
END;
