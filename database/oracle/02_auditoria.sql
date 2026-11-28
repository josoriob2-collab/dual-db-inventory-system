-- ITEM 2 - Auditoria

CREATE OR REPLACE TRIGGER tr_auditar_producto AFTER INSERT OR UPDATE OR DELETE ON producto FOR EACH ROW
DECLARE
    anterior VARCHAR2(400);
    nuevo VARCHAR2(400);
    registro NUMBER;
    op VARCHAR2(10);
BEGIN
    IF UPDATING AND :OLD.precio = :NEW.precio AND :OLD.stock = :NEW.stock THEN
           RETURN;
    END IF;
    IF NOT INSERTING THEN
        anterior := 'precio='||:OLD.precio||', stock='||:OLD.stock; registro := :OLD.id_producto;
    END IF;
    IF NOT DELETING THEN
        nuevo := 'precio='||:NEW.precio||', stock='||:NEW.stock; registro := :NEW.id_producto;
    END IF;
    IF INSERTING THEN
        op := 'INSERT'; ELSIF UPDATING THEN op := 'UPDATE'; ELSE op := 'DELETE';
    END IF;
    INSERT INTO auditoria(tabla, operacion, id_registro, dato_anterior, dato_nuevo) VALUES ('producto', op, registro, anterior, nuevo);
END;

INSERT INTO producto(nombre, precio, stock) VALUES ('Temporal', 1000, 10);
SELECT * FROM auditoria ORDER BY id_aud;
UPDATE producto SET precio = 1200 WHERE nombre = 'Temporal';
SELECT * FROM auditoria ORDER BY id_aud;
UPDATE producto SET nombre = 'Temporal renombrado' WHERE nombre = 'Temporal';
SELECT COUNT(*) AS auditorias_esperadas_2 FROM auditoria;
DELETE FROM producto WHERE nombre = 'Temporal renombrado';
COMMIT;
SELECT * FROM auditoria ORDER BY id_aud;

DECLARE
    correcto NUMBER;
BEGIN
    SELECT CASE WHEN ((SELECT COUNT(*) FROM auditoria) = 3
        AND (SELECT COUNT(*) FROM auditoria WHERE operacion = 'INSERT' AND dato_anterior IS NULL AND dato_nuevo LIKE '%1000%') = 1
        AND (SELECT COUNT(*) FROM auditoria WHERE operacion = 'UPDATE' AND dato_anterior LIKE '%1000%' AND dato_nuevo LIKE '%1200%') = 1
        AND (SELECT COUNT(*) FROM auditoria WHERE operacion = 'DELETE' AND dato_nuevo IS NULL) = 1) THEN 1 ELSE 0 END INTO correcto FROM dual;
    IF correcto = 0 THEN
        RAISE_APPLICATION_ERROR(-20990, 'FALLO: auditoria completa');
    END IF;
    DBMS_OUTPUT.PUT_LINE('OK: auditoria completa');
END;
