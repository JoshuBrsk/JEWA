-- =====================================================================
-- Veterinaria JEWA - Datos iniciales (roles y catálogos)
-- Ejecutar DESPUÉS de crear las tablas. Se puede correr más de una vez:
-- cada bloque solo inserta si su tabla está vacía.
-- El usuario administrador lo crea la aplicación al arrancar (SeedInicial.cs),
-- porque el hash de la contraseña lo genera C#.
-- =====================================================================

USE db83536;
GO

-- Roles (los nombres deben coincidir con los del menú y los [Authorize])
IF NOT EXISTS (SELECT 1 FROM seguridad.Rol)
    INSERT INTO seguridad.Rol (Nombre)
    VALUES (N'Administrador'), (N'Recepcionista'), (N'Veterinario');

-- Estados y tipos de cita
IF NOT EXISTS (SELECT 1 FROM catalogo.EstadoCita)
    INSERT INTO catalogo.EstadoCita (Nombre)
    VALUES (N'Programada'), (N'Confirmada'), (N'Atendida'), (N'Cancelada'), (N'No asistió');

IF NOT EXISTS (SELECT 1 FROM catalogo.TipoCita)
    INSERT INTO catalogo.TipoCita (Nombre)
    VALUES (N'Consulta general'), (N'Vacunación'), (N'Desparasitación'), (N'Control'), (N'Cirugía');

-- Especies y razas
IF NOT EXISTS (SELECT 1 FROM catalogo.Especie)
    INSERT INTO catalogo.Especie (Nombre)
    VALUES (N'Perro'), (N'Gato'), (N'Ave'), (N'Conejo'), (N'Otro');

IF NOT EXISTS (SELECT 1 FROM catalogo.Raza)
    INSERT INTO catalogo.Raza (EspecieId, Nombre)
    SELECT e.EspecieId, v.Raza
    FROM (VALUES
            (N'Perro',  N'Mestizo'),
            (N'Perro',  N'Labrador'),
            (N'Perro',  N'Pastor Alemán'),
            (N'Perro',  N'Poodle'),
            (N'Gato',   N'Mestizo'),
            (N'Gato',   N'Siamés'),
            (N'Gato',   N'Persa'),
            (N'Ave',    N'Canario'),
            (N'Conejo', N'Mestizo'),
            (N'Otro',   N'Otra')
         ) AS v (Especie, Raza)
    INNER JOIN catalogo.Especie e ON e.Nombre = v.Especie;
GO
