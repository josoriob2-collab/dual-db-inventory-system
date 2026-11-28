SET ECHO OFF
SET VERIFY OFF
SET DEFINE ON
SET SERVEROUTPUT ON
WHENEVER OSERROR EXIT FAILURE ROLLBACK
WHENEVER SQLERROR EXIT FAILURE ROLLBACK

-- Ejecutar como administrador de la PDB. &1 es el servicio Easy Connect.
DEFINE destino = &1
PROMPT Configuracion inicial Oracle - esquema de pruebas TIENDA
ACCEPT confirmacion CHAR PROMPT 'Se recrearan las tablas de TIENDA. Escriba SI: '
BEGIN
    IF UPPER('&confirmacion') <> 'SI' THEN
        RAISE_APPLICATION_ERROR(-20999, 'Ejecucion cancelada');
    END IF;
    IF SYS_CONTEXT('USERENV','CON_NAME') = 'CDB$ROOT' THEN
        RAISE_APPLICATION_ERROR(-20998, 'Conecte a una PDB, no a CDB$ROOT');
    END IF;
END;
/
UNDEFINE confirmacion
PROMPT Si TIENDA existe, la clave de creacion se ignora y no se cambia su clave.
ACCEPT clave_nueva CHAR PROMPT 'Clave para TIENDA nueva (solo letras y numeros): ' HIDE
DECLARE
    cantidad NUMBER;
    espacio VARCHAR2(128);
    clave VARCHAR2(128) := '&clave_nueva';
BEGIN
    SELECT COUNT(*) INTO cantidad FROM dba_users WHERE username = 'TIENDA';
    IF cantidad = 0 THEN
        IF NOT REGEXP_LIKE(clave, '^[A-Za-z][A-Za-z0-9]{11,29}$') THEN
            RAISE_APPLICATION_ERROR(-20997, 'Clave nueva: 12 a 30 caracteres alfanumericos, comienza con letra');
        END IF;
        EXECUTE IMMEDIATE 'CREATE USER tienda IDENTIFIED BY "' || clave || '"';
    END IF;
    EXECUTE IMMEDIATE 'GRANT CREATE SESSION, CREATE TABLE, CREATE PROCEDURE, CREATE TRIGGER, CREATE SEQUENCE TO tienda';
    SELECT default_tablespace INTO espacio FROM dba_users WHERE username = 'TIENDA';
    EXECUTE IMMEDIATE 'ALTER USER tienda QUOTA 100M ON ' || DBMS_ASSERT.ENQUOTE_NAME(espacio, FALSE);
END;
/
UNDEFINE clave_nueva
PROMPT Introduzca la clave real del usuario TIENDA.
CONNECT tienda@"&destino"
UNDEFINE destino
SET DEFINE OFF
WHENEVER SQLERROR EXIT FAILURE ROLLBACK
BEGIN
    IF USER <> 'TIENDA' OR SYS_CONTEXT('USERENV','CON_NAME') = 'CDB$ROOT' THEN
        RAISE_APPLICATION_ERROR(-20996, 'Conexion de pruebas incorrecta');
    END IF;
END;
/

SET SERVEROUTPUT ON
SET AUTOCOMMIT OFF
SET LINESIZE 220
WHENEVER SQLERROR EXIT FAILURE ROLLBACK


@@actividad_final_oracle.sql
EXIT SUCCESS COMMIT
