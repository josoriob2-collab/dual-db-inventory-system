\set ON_ERROR_STOP on
\echo Configuracion inicial PostgreSQL - base de pruebas tienda
\prompt 'Se recrearan las tablas de tienda. Escriba SI para continuar: ' confirmacion
SELECT upper(:'confirmacion') = 'SI' AS continuar \gset
\if :continuar
\else
  \echo Ejecucion cancelada.
  \quit
\endif
SELECT 'CREATE DATABASE tienda' WHERE NOT EXISTS
    (SELECT 1 FROM pg_database WHERE datname = 'tienda')
\gexec
\connect tienda
SET search_path TO public;


\ir actividad_final_postgres.sql
