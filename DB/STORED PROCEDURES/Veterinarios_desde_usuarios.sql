-- =====================================================================
-- Veterinaria JEWA - Veterinarios tomados de los usuarios con rol Veterinario
-- Mismas convenciones que los demás scripts de procedimientos.
-- Ejecutar completo en SSMS, una sola vez.
-- =====================================================================
-- POR QUÉ HACE FALTA
--   clinico.Consulta (y Cita y Vacuna) guardan el veterinario como
--   VeterinarioId -> clinico.Personal(PersonalId), no como UsuarioId.
--   Por eso cada usuario con rol Veterinario necesita una fila en Personal.
--   usp_Veterinario_Sincronizar la crea sola (es idempotente) y
--   usp_Veterinario_Listar devuelve únicamente a esos usuarios.
-- REGLAS
--   * Se crea la fila para usuarios ACTIVOS con rol 'Veterinario' que no tengan
--     ninguna fila en Personal. Nombre = nombre de usuario, Apellido = vacío
--     (Usuario no guarda nombre ni apellido; se pueden corregir con un UPDATE).
--   * Si ya existe una fila en Personal para ese usuario, no se toca.
--   * El listado solo muestra Personal con Cargo = 'Veterinario' y Activo = 1
--     vinculado a un usuario ACTIVO con rol 'Veterinario'.
-- =====================================================================

USE VeterinariaJEWA;
GO

CREATE OR ALTER PROCEDURE clinico.usp_Veterinario_Sincronizar
    @UsuarioEjecutorId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        DECLARE @Nuevos TABLE (PersonalId INT NOT NULL, UsuarioId INT NOT NULL);

        BEGIN TRANSACTION;
            IF @UsuarioEjecutorId IS NOT NULL
               AND NOT EXISTS (SELECT 1 FROM seguridad.Usuario
                               WHERE UsuarioId = @UsuarioEjecutorId AND Activo = 1)
                THROW 50002, N'El usuario que ejecuta la acción no existe o está inactivo.', 1;

            INSERT INTO clinico.Personal (UsuarioId, Nombre, Apellido, Cargo)
            OUTPUT inserted.PersonalId, inserted.UsuarioId INTO @Nuevos (PersonalId, UsuarioId)
            SELECT u.UsuarioId, u.NombreUsuario, N'', N'Veterinario'
            FROM seguridad.Usuario AS u
            INNER JOIN seguridad.Rol AS r ON r.RolId = u.RolId
            WHERE r.Nombre = N'Veterinario'
              AND u.Activo = 1
              AND NOT EXISTS (SELECT 1
                              FROM clinico.Personal AS p WITH (UPDLOCK, HOLDLOCK)
                              WHERE p.UsuarioId = u.UsuarioId);

            INSERT INTO auditoria.Bitacora (UsuarioId, Accion, Tabla, RegistroId, Detalle)
            SELECT @UsuarioEjecutorId, N'INSERT', N'clinico.Personal', n.PersonalId,
                   N'Veterinario vinculado al usuario ' + u.NombreUsuario
            FROM @Nuevos AS n
            INNER JOIN seguridad.Usuario AS u ON u.UsuarioId = n.UsuarioId;
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

-- Mismas columnas que usp_Personal_Listar, pero solo usuarios veterinarios activos.
CREATE OR ALTER PROCEDURE clinico.usp_Veterinario_Listar
AS
BEGIN
    SET NOCOUNT ON;

    SELECT p.PersonalId, p.UsuarioId, p.Nombre, p.Apellido, p.Telefono, p.Cargo, p.Activo
    FROM clinico.Personal AS p
    INNER JOIN seguridad.Usuario AS u ON u.UsuarioId = p.UsuarioId
    INNER JOIN seguridad.Rol AS r ON r.RolId = u.RolId
    WHERE p.Cargo = N'Veterinario'
      AND p.Activo = 1
      AND u.Activo = 1
      AND r.Nombre = N'Veterinario'
    ORDER BY p.Nombre, p.Apellido;
END
GO
