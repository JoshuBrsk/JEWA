-- =====================================================================
-- Veterinaria JEWA - Procedimientos almacenados: Seguridad y Clientes
-- =====================================================================
-- CONVENCIONES (estándar de SP)
--   * Nombre: esquema.usp_Entidad_Accion
--   * SPs de escritura: SET XACT_ABORT ON + TRY/CATCH + transacción + THROW
--   * Errores de negocio (SqlException.Number en C#):
--        50001 = datos inválidos
--        50002 = el registro no existe
--        50003 = registro duplicado
--   * Los SP "Crear" devuelven el nuevo Id con un SELECT
--     (en Dapper: ExecuteScalarAsync<int>)
--   * Auditoría: los SP de escritura reciben @UsuarioEjecutorId INT = NULL
--     y registran en auditoria.Bitacora dentro de la misma transacción.
--     Si se envía, el ejecutor debe existir y estar activo.
--   * La contraseña NUNCA llega en texto plano: C# genera el hash.
--   * Los parámetros de texto son MÁS ANCHOS que la columna a propósito:
--     así se valida la longitud y se lanza 50001 en vez de truncar.
--   * Orden dentro de cada SP de escritura:
--        1. Normalizar (trim)
--        2. Validar datos (50001), fuera de la transacción
--        3. BEGIN TRAN -> existencia (50002) y duplicados (50003) con
--           UPDLOCK/HOLDLOCK -> lógica -> bitácora -> COMMIT
--   * El CATCH traduce violaciones de índice único (2601/2627) a 50003.
-- =====================================================================

USE VeterinariaJEWA;
GO

-- =====================================================================
-- SEGURIDAD - USUARIOS
-- =====================================================================

-- Login: devuelve el usuario activo con su hash. C# verifica la contraseña.
-- Sin filas = usuario inexistente, inactivo o dato vacío (mensaje genérico).
CREATE OR ALTER PROCEDURE seguridad.usp_Usuario_Login
    @NombreUsuario NVARCHAR(100)
AS
BEGIN
    SET NOCOUNT ON;

    SET @NombreUsuario = NULLIF(LTRIM(RTRIM(@NombreUsuario)), N'');

    SELECT u.UsuarioId, u.NombreUsuario, u.Correo, u.ContrasenaHash,
           u.RolId, r.Nombre AS Rol
    FROM seguridad.Usuario u
    INNER JOIN seguridad.Rol r ON r.RolId = u.RolId
    WHERE u.NombreUsuario = @NombreUsuario
      AND u.Activo = 1;
END
GO

CREATE OR ALTER PROCEDURE seguridad.usp_Usuario_Crear
    @RolId          INT,
    @NombreUsuario  NVARCHAR(100),
    @Correo         NVARCHAR(200),
    @ContrasenaHash NVARCHAR(500),
    @UsuarioEjecutorId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        DECLARE @Id INT;

        SET @NombreUsuario  = LTRIM(RTRIM(@NombreUsuario));
        SET @Correo         = LTRIM(RTRIM(@Correo));
        SET @ContrasenaHash = LTRIM(RTRIM(@ContrasenaHash));

        -- Datos
        IF @RolId IS NULL
            THROW 50001, N'El rol es obligatorio.', 1;
        IF ISNULL(@NombreUsuario, N'') = N'' OR LEN(@NombreUsuario) < 3 OR LEN(@NombreUsuario) > 50
            THROW 50001, N'El nombre de usuario es obligatorio y debe tener entre 3 y 50 caracteres.', 1;
        IF @NombreUsuario LIKE N'%[^a-zA-Z0-9._-]%'
            THROW 50001, N'El nombre de usuario solo admite letras, números, punto, guion y guion bajo (sin espacios).', 1;
        IF ISNULL(@Correo, N'') = N''
            THROW 50001, N'El correo es obligatorio.', 1;
        IF LEN(@Correo) > 100
            THROW 50001, N'El correo no puede superar los 100 caracteres.', 1;
        IF @Correo NOT LIKE N'%_@_%.__%'
           OR @Correo LIKE N'%@%@%'
           OR @Correo LIKE N'%..%'
           OR @Correo LIKE N'.%' OR @Correo LIKE N'%.'
           OR @Correo LIKE N'%.@%' OR @Correo LIKE N'%@.%'
           OR @Correo LIKE N'%[^a-zA-Z0-9@._+-]%'
            THROW 50001, N'El correo no es válido.', 1;
        IF ISNULL(@ContrasenaHash, N'') = N''
            THROW 50001, N'La contraseña es obligatoria.', 1;
        IF LEN(@ContrasenaHash) < 20 OR LEN(@ContrasenaHash) > 255 OR @ContrasenaHash LIKE N'% %'
            THROW 50001, N'El hash de la contraseña no es válido.', 1;

        BEGIN TRANSACTION;
            IF @UsuarioEjecutorId IS NOT NULL
               AND NOT EXISTS (SELECT 1 FROM seguridad.Usuario
                               WHERE UsuarioId = @UsuarioEjecutorId AND Activo = 1)
                THROW 50002, N'El usuario que ejecuta la acción no existe o está inactivo.', 1;
            IF NOT EXISTS (SELECT 1 FROM seguridad.Rol WHERE RolId = @RolId)
                THROW 50002, N'El rol indicado no existe.', 1;
            IF EXISTS (SELECT 1 FROM seguridad.Usuario WITH (UPDLOCK, HOLDLOCK)
                       WHERE NombreUsuario = @NombreUsuario)
                THROW 50003, N'Ya existe un usuario con ese nombre de usuario.', 1;
            IF EXISTS (SELECT 1 FROM seguridad.Usuario WITH (UPDLOCK, HOLDLOCK)
                       WHERE Correo = @Correo)
                THROW 50003, N'Ya existe un usuario con ese correo.', 1;

            INSERT INTO seguridad.Usuario (RolId, NombreUsuario, Correo, ContrasenaHash)
            VALUES (@RolId, @NombreUsuario, @Correo, @ContrasenaHash);

            SET @Id = SCOPE_IDENTITY();

            INSERT INTO auditoria.Bitacora (UsuarioId, Accion, Tabla, RegistroId, Detalle)
            VALUES (@UsuarioEjecutorId, N'INSERT', N'seguridad.Usuario', @Id, N'Usuario: ' + @NombreUsuario);
        COMMIT TRANSACTION;

        SELECT @Id AS UsuarioId;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        IF ERROR_NUMBER() IN (2601, 2627)
            THROW 50003, N'Ya existe un usuario con ese nombre de usuario o correo.', 1;
        THROW;
    END CATCH
END
GO

-- Edita rol y correo (el nombre de usuario no cambia)
CREATE OR ALTER PROCEDURE seguridad.usp_Usuario_Actualizar
    @UsuarioId INT,
    @RolId     INT,
    @Correo    NVARCHAR(200),
    @UsuarioEjecutorId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        SET @Correo = LTRIM(RTRIM(@Correo));

        -- Datos
        IF @UsuarioId IS NULL
            THROW 50001, N'El usuario es obligatorio.', 1;
        IF @RolId IS NULL
            THROW 50001, N'El rol es obligatorio.', 1;
        IF ISNULL(@Correo, N'') = N''
            THROW 50001, N'El correo es obligatorio.', 1;
        IF LEN(@Correo) > 100
            THROW 50001, N'El correo no puede superar los 100 caracteres.', 1;
        IF @Correo NOT LIKE N'%_@_%.__%'
           OR @Correo LIKE N'%@%@%'
           OR @Correo LIKE N'%..%'
           OR @Correo LIKE N'.%' OR @Correo LIKE N'%.'
           OR @Correo LIKE N'%.@%' OR @Correo LIKE N'%@.%'
           OR @Correo LIKE N'%[^a-zA-Z0-9@._+-]%'
            THROW 50001, N'El correo no es válido.', 1;

        BEGIN TRANSACTION;
            IF @UsuarioEjecutorId IS NOT NULL
               AND NOT EXISTS (SELECT 1 FROM seguridad.Usuario
                               WHERE UsuarioId = @UsuarioEjecutorId AND Activo = 1)
                THROW 50002, N'El usuario que ejecuta la acción no existe o está inactivo.', 1;
            IF NOT EXISTS (SELECT 1 FROM seguridad.Usuario WITH (UPDLOCK, HOLDLOCK)
                           WHERE UsuarioId = @UsuarioId)
                THROW 50002, N'El usuario no existe.', 1;
            IF NOT EXISTS (SELECT 1 FROM seguridad.Rol WHERE RolId = @RolId)
                THROW 50002, N'El rol indicado no existe.', 1;
            IF EXISTS (SELECT 1 FROM seguridad.Usuario WITH (UPDLOCK, HOLDLOCK)
                       WHERE Correo = @Correo AND UsuarioId <> @UsuarioId)
                THROW 50003, N'Ya existe otro usuario con ese correo.', 1;

            UPDATE seguridad.Usuario
            SET RolId  = @RolId,
                Correo = @Correo
            WHERE UsuarioId = @UsuarioId;

            INSERT INTO auditoria.Bitacora (UsuarioId, Accion, Tabla, RegistroId, Detalle)
            VALUES (@UsuarioEjecutorId, N'UPDATE', N'seguridad.Usuario', @UsuarioId,
                    N'RolId=' + CAST(@RolId AS NVARCHAR(10)) + N', Correo=' + @Correo);
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        IF ERROR_NUMBER() IN (2601, 2627)
            THROW 50003, N'Ya existe otro usuario con ese correo.', 1;
        THROW;
    END CATCH
END
GO

-- Sirve para cambio y recuperación de contraseña (C# genera el hash nuevo)
CREATE OR ALTER PROCEDURE seguridad.usp_Usuario_CambiarContrasena
    @UsuarioId      INT,
    @ContrasenaHash NVARCHAR(500),
    @UsuarioEjecutorId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        SET @ContrasenaHash = LTRIM(RTRIM(@ContrasenaHash));

        -- Datos
        IF @UsuarioId IS NULL
            THROW 50001, N'El usuario es obligatorio.', 1;
        IF ISNULL(@ContrasenaHash, N'') = N''
            THROW 50001, N'La contraseña es obligatoria.', 1;
        IF LEN(@ContrasenaHash) < 20 OR LEN(@ContrasenaHash) > 255 OR @ContrasenaHash LIKE N'% %'
            THROW 50001, N'El hash de la contraseña no es válido.', 1;

        BEGIN TRANSACTION;
            IF @UsuarioEjecutorId IS NOT NULL
               AND NOT EXISTS (SELECT 1 FROM seguridad.Usuario
                               WHERE UsuarioId = @UsuarioEjecutorId AND Activo = 1)
                THROW 50002, N'El usuario que ejecuta la acción no existe o está inactivo.', 1;
            IF NOT EXISTS (SELECT 1 FROM seguridad.Usuario WITH (UPDLOCK, HOLDLOCK)
                           WHERE UsuarioId = @UsuarioId)
                THROW 50002, N'El usuario no existe.', 1;

            UPDATE seguridad.Usuario
            SET ContrasenaHash = @ContrasenaHash
            WHERE UsuarioId = @UsuarioId;

            INSERT INTO auditoria.Bitacora (UsuarioId, Accion, Tabla, RegistroId, Detalle)
            VALUES (@UsuarioEjecutorId, N'UPDATE', N'seguridad.Usuario', @UsuarioId, N'Contraseña cambiada');
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

-- Baja lógica (@Activo = 0) o reactivación (@Activo = 1)
-- Si ya está en el estado pedido, no hace nada (no da error ni audita).
CREATE OR ALTER PROCEDURE seguridad.usp_Usuario_CambiarEstado
    @UsuarioId INT,
    @Activo    BIT,
    @UsuarioEjecutorId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        DECLARE @ActivoActual BIT;

        -- Datos
        IF @UsuarioId IS NULL
            THROW 50001, N'El usuario es obligatorio.', 1;
        IF @Activo IS NULL
            THROW 50001, N'El estado es obligatorio.', 1;
        IF @Activo = 0 AND @UsuarioEjecutorId = @UsuarioId
            THROW 50001, N'Un usuario no puede desactivarse a sí mismo.', 1;

        BEGIN TRANSACTION;
            IF @UsuarioEjecutorId IS NOT NULL
               AND NOT EXISTS (SELECT 1 FROM seguridad.Usuario
                               WHERE UsuarioId = @UsuarioEjecutorId AND Activo = 1)
                THROW 50002, N'El usuario que ejecuta la acción no existe o está inactivo.', 1;

            SELECT @ActivoActual = Activo
            FROM seguridad.Usuario WITH (UPDLOCK, HOLDLOCK)
            WHERE UsuarioId = @UsuarioId;

            IF @@ROWCOUNT = 0
                THROW 50002, N'El usuario no existe.', 1;

            IF @ActivoActual <> @Activo
            BEGIN
                UPDATE seguridad.Usuario
                SET Activo = @Activo
                WHERE UsuarioId = @UsuarioId;

                INSERT INTO auditoria.Bitacora (UsuarioId, Accion, Tabla, RegistroId, Detalle)
                VALUES (@UsuarioEjecutorId, N'UPDATE', N'seguridad.Usuario', @UsuarioId,
                        N'Activo=' + CAST(@Activo AS NVARCHAR(1)));
            END
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

CREATE OR ALTER PROCEDURE seguridad.usp_Usuario_ObtenerPorId
    @UsuarioId INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT u.UsuarioId, u.NombreUsuario, u.Correo, u.RolId, r.Nombre AS Rol, u.Activo
    FROM seguridad.Usuario u
    INNER JOIN seguridad.Rol r ON r.RolId = u.RolId
    WHERE u.UsuarioId = @UsuarioId;
END
GO

CREATE OR ALTER PROCEDURE seguridad.usp_Usuario_Listar
    @SoloActivos BIT = 1
AS
BEGIN
    SET NOCOUNT ON;

    SET @SoloActivos = ISNULL(@SoloActivos, 1);

    SELECT u.UsuarioId, u.NombreUsuario, u.Correo, u.RolId, r.Nombre AS Rol, u.Activo
    FROM seguridad.Usuario u
    INNER JOIN seguridad.Rol r ON r.RolId = u.RolId
    WHERE (@SoloActivos = 0 OR u.Activo = 1)
    ORDER BY u.NombreUsuario;
END
GO

-- =====================================================================
-- SEGURIDAD - ROLES Y PERMISOS
-- =====================================================================

CREATE OR ALTER PROCEDURE seguridad.usp_Rol_Crear
    @Nombre NVARCHAR(100),
    @UsuarioEjecutorId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        DECLARE @Id INT;

        SET @Nombre = LTRIM(RTRIM(@Nombre));

        -- Datos
        IF ISNULL(@Nombre, N'') = N''
            THROW 50001, N'El nombre del rol es obligatorio.', 1;
        IF LEN(@Nombre) < 3 OR LEN(@Nombre) > 50
            THROW 50001, N'El nombre del rol debe tener entre 3 y 50 caracteres.', 1;
        IF @Nombre LIKE N'%[' + NCHAR(9) + NCHAR(10) + NCHAR(13) + N']%'
            THROW 50001, N'El nombre del rol contiene caracteres no permitidos.', 1;

        BEGIN TRANSACTION;
            IF @UsuarioEjecutorId IS NOT NULL
               AND NOT EXISTS (SELECT 1 FROM seguridad.Usuario
                               WHERE UsuarioId = @UsuarioEjecutorId AND Activo = 1)
                THROW 50002, N'El usuario que ejecuta la acción no existe o está inactivo.', 1;
            IF EXISTS (SELECT 1 FROM seguridad.Rol WITH (UPDLOCK, HOLDLOCK)
                       WHERE Nombre = @Nombre)
                THROW 50003, N'Ya existe un rol con ese nombre.', 1;

            INSERT INTO seguridad.Rol (Nombre) VALUES (@Nombre);

            SET @Id = SCOPE_IDENTITY();

            INSERT INTO auditoria.Bitacora (UsuarioId, Accion, Tabla, RegistroId, Detalle)
            VALUES (@UsuarioEjecutorId, N'INSERT', N'seguridad.Rol', @Id, @Nombre);
        COMMIT TRANSACTION;

        SELECT @Id AS RolId;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        IF ERROR_NUMBER() IN (2601, 2627)
            THROW 50003, N'Ya existe un rol con ese nombre.', 1;
        THROW;
    END CATCH
END
GO

CREATE OR ALTER PROCEDURE seguridad.usp_Rol_Listar
AS
BEGIN
    SET NOCOUNT ON;

    SELECT RolId, Nombre
    FROM seguridad.Rol
    ORDER BY Nombre;
END
GO

CREATE OR ALTER PROCEDURE seguridad.usp_Permiso_Listar
AS
BEGIN
    SET NOCOUNT ON;

    SELECT PermisoId, Nombre
    FROM seguridad.Permiso
    ORDER BY Nombre;
END
GO

-- Permisos asignados a un rol (se usa después del login)
CREATE OR ALTER PROCEDURE seguridad.usp_Rol_ObtenerPermisos
    @RolId INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT p.PermisoId, p.Nombre
    FROM seguridad.RolPermiso rp
    INNER JOIN seguridad.Permiso p ON p.PermisoId = rp.PermisoId
    WHERE rp.RolId = @RolId
    ORDER BY p.Nombre;
END
GO

-- Si el permiso ya estaba asignado, no hace nada (no da error)
CREATE OR ALTER PROCEDURE seguridad.usp_Rol_AsignarPermiso
    @RolId     INT,
    @PermisoId INT,
    @UsuarioEjecutorId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        -- Datos
        IF @RolId IS NULL
            THROW 50001, N'El rol es obligatorio.', 1;
        IF @PermisoId IS NULL
            THROW 50001, N'El permiso es obligatorio.', 1;

        BEGIN TRANSACTION;
            IF @UsuarioEjecutorId IS NOT NULL
               AND NOT EXISTS (SELECT 1 FROM seguridad.Usuario
                               WHERE UsuarioId = @UsuarioEjecutorId AND Activo = 1)
                THROW 50002, N'El usuario que ejecuta la acción no existe o está inactivo.', 1;
            IF NOT EXISTS (SELECT 1 FROM seguridad.Rol WHERE RolId = @RolId)
                THROW 50002, N'El rol no existe.', 1;
            IF NOT EXISTS (SELECT 1 FROM seguridad.Permiso WHERE PermisoId = @PermisoId)
                THROW 50002, N'El permiso no existe.', 1;

            IF NOT EXISTS (SELECT 1 FROM seguridad.RolPermiso WITH (UPDLOCK, HOLDLOCK)
                           WHERE RolId = @RolId AND PermisoId = @PermisoId)
            BEGIN
                INSERT INTO seguridad.RolPermiso (RolId, PermisoId)
                VALUES (@RolId, @PermisoId);

                INSERT INTO auditoria.Bitacora (UsuarioId, Accion, Tabla, RegistroId, Detalle)
                VALUES (@UsuarioEjecutorId, N'INSERT', N'seguridad.RolPermiso', @RolId,
                        N'PermisoId=' + CAST(@PermisoId AS NVARCHAR(10)));
            END
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

-- Si el permiso no estaba asignado, no hace nada (no da error)
CREATE OR ALTER PROCEDURE seguridad.usp_Rol_QuitarPermiso
    @RolId     INT,
    @PermisoId INT,
    @UsuarioEjecutorId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        -- Datos
        IF @RolId IS NULL
            THROW 50001, N'El rol es obligatorio.', 1;
        IF @PermisoId IS NULL
            THROW 50001, N'El permiso es obligatorio.', 1;

        BEGIN TRANSACTION;
            IF @UsuarioEjecutorId IS NOT NULL
               AND NOT EXISTS (SELECT 1 FROM seguridad.Usuario
                               WHERE UsuarioId = @UsuarioEjecutorId AND Activo = 1)
                THROW 50002, N'El usuario que ejecuta la acción no existe o está inactivo.', 1;
            IF NOT EXISTS (SELECT 1 FROM seguridad.Rol WHERE RolId = @RolId)
                THROW 50002, N'El rol no existe.', 1;
            IF NOT EXISTS (SELECT 1 FROM seguridad.Permiso WHERE PermisoId = @PermisoId)
                THROW 50002, N'El permiso no existe.', 1;

            DELETE FROM seguridad.RolPermiso
            WHERE RolId = @RolId AND PermisoId = @PermisoId;

            IF @@ROWCOUNT > 0
                INSERT INTO auditoria.Bitacora (UsuarioId, Accion, Tabla, RegistroId, Detalle)
                VALUES (@UsuarioEjecutorId, N'DELETE', N'seguridad.RolPermiso', @RolId,
                        N'PermisoId=' + CAST(@PermisoId AS NVARCHAR(10)));
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

-- =====================================================================
-- CLIENTES (alta, edición, baja y búsqueda)
-- =====================================================================

CREATE OR ALTER PROCEDURE clinico.usp_Cliente_Crear
    @Nombre    NVARCHAR(200),
    @Apellido  NVARCHAR(200),
    @Telefono  NVARCHAR(50),
    @Correo    NVARCHAR(200) = NULL,
    @Direccion NVARCHAR(400) = NULL,
    @UsuarioEjecutorId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        DECLARE @Id INT, @Digitos INT;

        SET @Nombre    = LTRIM(RTRIM(@Nombre));
        SET @Apellido  = LTRIM(RTRIM(@Apellido));
        SET @Telefono  = LTRIM(RTRIM(@Telefono));
        SET @Correo    = NULLIF(LTRIM(RTRIM(@Correo)), N'');
        SET @Direccion = NULLIF(LTRIM(RTRIM(@Direccion)), N'');
        SET @Digitos   = LEN(REPLACE(REPLACE(REPLACE(@Telefono, N' ', N''), N'-', N''), N'+', N''));

        -- Nombre
        IF ISNULL(@Nombre, N'') = N''
            THROW 50001, N'El nombre es obligatorio.', 1;
        IF LEN(@Nombre) < 2 OR LEN(@Nombre) > 100
            THROW 50001, N'El nombre debe tener entre 2 y 100 caracteres.', 1;
        IF @Nombre LIKE N'%[^a-zA-ZáéíóúÁÉÍÓÚàèìòùÀÈÌÒÙäëïöüÄËÏÖÜñÑçÇ ''.-]%'
            THROW 50001, N'El nombre solo admite letras, espacios, apóstrofo, punto y guion.', 1;

        -- Apellido
        IF ISNULL(@Apellido, N'') = N''
            THROW 50001, N'El apellido es obligatorio.', 1;
        IF LEN(@Apellido) < 2 OR LEN(@Apellido) > 100
            THROW 50001, N'El apellido debe tener entre 2 y 100 caracteres.', 1;
        IF @Apellido LIKE N'%[^a-zA-ZáéíóúÁÉÍÓÚàèìòùÀÈÌÒÙäëïöüÄËÏÖÜñÑçÇ ''.-]%'
            THROW 50001, N'El apellido solo admite letras, espacios, apóstrofo, punto y guion.', 1;

        -- Teléfono
        IF ISNULL(@Telefono, N'') = N''
            THROW 50001, N'El teléfono es obligatorio.', 1;
        IF LEN(@Telefono) > 20
            THROW 50001, N'El teléfono no puede superar los 20 caracteres.', 1;
        IF @Telefono LIKE N'%[^0-9+ -]%'
            THROW 50001, N'El teléfono solo admite números, espacios, + y -.', 1;
        IF @Digitos < 7 OR @Digitos > 15
            THROW 50001, N'El teléfono debe tener entre 7 y 15 dígitos.', 1;
        IF CHARINDEX(N'+', @Telefono, 2) > 0
            THROW 50001, N'El signo + solo puede ir al inicio del teléfono.', 1;

        -- Correo (opcional)
        IF @Correo IS NOT NULL AND LEN(@Correo) > 100
            THROW 50001, N'El correo no puede superar los 100 caracteres.', 1;
        IF @Correo IS NOT NULL
           AND (   @Correo NOT LIKE N'%_@_%.__%'
                OR @Correo LIKE N'%@%@%'
                OR @Correo LIKE N'%..%'
                OR @Correo LIKE N'.%' OR @Correo LIKE N'%.'
                OR @Correo LIKE N'%.@%' OR @Correo LIKE N'%@.%'
                OR @Correo LIKE N'%[^a-zA-Z0-9@._+-]%')
            THROW 50001, N'El correo no es válido.', 1;

        -- Dirección (opcional)
        IF @Direccion IS NOT NULL AND (LEN(@Direccion) < 5 OR LEN(@Direccion) > 200)
            THROW 50001, N'La dirección debe tener entre 5 y 200 caracteres.', 1;
        IF @Direccion LIKE N'%[' + NCHAR(9) + NCHAR(10) + NCHAR(13) + N']%'
            THROW 50001, N'La dirección contiene caracteres no permitidos (tabulaciones o saltos de línea).', 1;

        BEGIN TRANSACTION;
            IF @UsuarioEjecutorId IS NOT NULL
               AND NOT EXISTS (SELECT 1 FROM seguridad.Usuario
                               WHERE UsuarioId = @UsuarioEjecutorId AND Activo = 1)
                THROW 50002, N'El usuario que ejecuta la acción no existe o está inactivo.', 1;
            IF EXISTS (SELECT 1 FROM clinico.Cliente WITH (UPDLOCK, HOLDLOCK)
                       WHERE Nombre = @Nombre AND Apellido = @Apellido AND Telefono = @Telefono)
                THROW 50003, N'Ya existe un cliente con ese nombre, apellido y teléfono.', 1;

            INSERT INTO clinico.Cliente (Nombre, Apellido, Telefono, Correo, Direccion)
            VALUES (@Nombre, @Apellido, @Telefono, @Correo, @Direccion);

            SET @Id = SCOPE_IDENTITY();

            INSERT INTO auditoria.Bitacora (UsuarioId, Accion, Tabla, RegistroId, Detalle)
            VALUES (@UsuarioEjecutorId, N'INSERT', N'clinico.Cliente', @Id, @Nombre + N' ' + @Apellido);
        COMMIT TRANSACTION;

        SELECT @Id AS ClienteId;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        IF ERROR_NUMBER() IN (2601, 2627)
            THROW 50003, N'Ya existe un cliente con esos datos.', 1;
        THROW;
    END CATCH
END
GO

CREATE OR ALTER PROCEDURE clinico.usp_Cliente_Actualizar
    @ClienteId INT,
    @Nombre    NVARCHAR(200),
    @Apellido  NVARCHAR(200),
    @Telefono  NVARCHAR(50),
    @Correo    NVARCHAR(200) = NULL,
    @Direccion NVARCHAR(400) = NULL,
    @UsuarioEjecutorId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        DECLARE @Digitos INT;

        SET @Nombre    = LTRIM(RTRIM(@Nombre));
        SET @Apellido  = LTRIM(RTRIM(@Apellido));
        SET @Telefono  = LTRIM(RTRIM(@Telefono));
        SET @Correo    = NULLIF(LTRIM(RTRIM(@Correo)), N'');
        SET @Direccion = NULLIF(LTRIM(RTRIM(@Direccion)), N'');
        SET @Digitos   = LEN(REPLACE(REPLACE(REPLACE(@Telefono, N' ', N''), N'-', N''), N'+', N''));

        IF @ClienteId IS NULL
            THROW 50001, N'El cliente es obligatorio.', 1;

        -- Nombre
        IF ISNULL(@Nombre, N'') = N''
            THROW 50001, N'El nombre es obligatorio.', 1;
        IF LEN(@Nombre) < 2 OR LEN(@Nombre) > 100
            THROW 50001, N'El nombre debe tener entre 2 y 100 caracteres.', 1;
        IF @Nombre LIKE N'%[^a-zA-ZáéíóúÁÉÍÓÚàèìòùÀÈÌÒÙäëïöüÄËÏÖÜñÑçÇ ''.-]%'
            THROW 50001, N'El nombre solo admite letras, espacios, apóstrofo, punto y guion.', 1;

        -- Apellido
        IF ISNULL(@Apellido, N'') = N''
            THROW 50001, N'El apellido es obligatorio.', 1;
        IF LEN(@Apellido) < 2 OR LEN(@Apellido) > 100
            THROW 50001, N'El apellido debe tener entre 2 y 100 caracteres.', 1;
        IF @Apellido LIKE N'%[^a-zA-ZáéíóúÁÉÍÓÚàèìòùÀÈÌÒÙäëïöüÄËÏÖÜñÑçÇ ''.-]%'
            THROW 50001, N'El apellido solo admite letras, espacios, apóstrofo, punto y guion.', 1;

        -- Teléfono
        IF ISNULL(@Telefono, N'') = N''
            THROW 50001, N'El teléfono es obligatorio.', 1;
        IF LEN(@Telefono) > 20
            THROW 50001, N'El teléfono no puede superar los 20 caracteres.', 1;
        IF @Telefono LIKE N'%[^0-9+ -]%'
            THROW 50001, N'El teléfono solo admite números, espacios, + y -.', 1;
        IF @Digitos < 7 OR @Digitos > 15
            THROW 50001, N'El teléfono debe tener entre 7 y 15 dígitos.', 1;
        IF CHARINDEX(N'+', @Telefono, 2) > 0
            THROW 50001, N'El signo + solo puede ir al inicio del teléfono.', 1;

        -- Correo (opcional)
        IF @Correo IS NOT NULL AND LEN(@Correo) > 100
            THROW 50001, N'El correo no puede superar los 100 caracteres.', 1;
        IF @Correo IS NOT NULL
           AND (   @Correo NOT LIKE N'%_@_%.__%'
                OR @Correo LIKE N'%@%@%'
                OR @Correo LIKE N'%..%'
                OR @Correo LIKE N'.%' OR @Correo LIKE N'%.'
                OR @Correo LIKE N'%.@%' OR @Correo LIKE N'%@.%'
                OR @Correo LIKE N'%[^a-zA-Z0-9@._+-]%')
            THROW 50001, N'El correo no es válido.', 1;

        -- Dirección (opcional)
        IF @Direccion IS NOT NULL AND (LEN(@Direccion) < 5 OR LEN(@Direccion) > 200)
            THROW 50001, N'La dirección debe tener entre 5 y 200 caracteres.', 1;
        IF @Direccion LIKE N'%[' + NCHAR(9) + NCHAR(10) + NCHAR(13) + N']%'
            THROW 50001, N'La dirección contiene caracteres no permitidos (tabulaciones o saltos de línea).', 1;

        BEGIN TRANSACTION;
            IF @UsuarioEjecutorId IS NOT NULL
               AND NOT EXISTS (SELECT 1 FROM seguridad.Usuario
                               WHERE UsuarioId = @UsuarioEjecutorId AND Activo = 1)
                THROW 50002, N'El usuario que ejecuta la acción no existe o está inactivo.', 1;
            IF NOT EXISTS (SELECT 1 FROM clinico.Cliente WITH (UPDLOCK, HOLDLOCK)
                           WHERE ClienteId = @ClienteId)
                THROW 50002, N'El cliente no existe.', 1;
            IF EXISTS (SELECT 1 FROM clinico.Cliente WITH (UPDLOCK, HOLDLOCK)
                       WHERE Nombre = @Nombre AND Apellido = @Apellido AND Telefono = @Telefono
                         AND ClienteId <> @ClienteId)
                THROW 50003, N'Ya existe otro cliente con ese nombre, apellido y teléfono.', 1;

            UPDATE clinico.Cliente
            SET Nombre    = @Nombre,
                Apellido  = @Apellido,
                Telefono  = @Telefono,
                Correo    = @Correo,
                Direccion = @Direccion
            WHERE ClienteId = @ClienteId;

            INSERT INTO auditoria.Bitacora (UsuarioId, Accion, Tabla, RegistroId, Detalle)
            VALUES (@UsuarioEjecutorId, N'UPDATE', N'clinico.Cliente', @ClienteId, @Nombre + N' ' + @Apellido);
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        IF ERROR_NUMBER() IN (2601, 2627)
            THROW 50003, N'Ya existe otro cliente con esos datos.', 1;
        THROW;
    END CATCH
END
GO

-- Baja lógica (@Activo = 0) o reactivación (@Activo = 1)
-- Si ya está en el estado pedido, no hace nada (no da error ni audita).
CREATE OR ALTER PROCEDURE clinico.usp_Cliente_CambiarEstado
    @ClienteId INT,
    @Activo    BIT,
    @UsuarioEjecutorId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        DECLARE @ActivoActual BIT;

        -- Datos
        IF @ClienteId IS NULL
            THROW 50001, N'El cliente es obligatorio.', 1;
        IF @Activo IS NULL
            THROW 50001, N'El estado es obligatorio.', 1;

        BEGIN TRANSACTION;
            IF @UsuarioEjecutorId IS NOT NULL
               AND NOT EXISTS (SELECT 1 FROM seguridad.Usuario
                               WHERE UsuarioId = @UsuarioEjecutorId AND Activo = 1)
                THROW 50002, N'El usuario que ejecuta la acción no existe o está inactivo.', 1;

            SELECT @ActivoActual = Activo
            FROM clinico.Cliente WITH (UPDLOCK, HOLDLOCK)
            WHERE ClienteId = @ClienteId;

            IF @@ROWCOUNT = 0
                THROW 50002, N'El cliente no existe.', 1;

            IF @ActivoActual <> @Activo
            BEGIN
                UPDATE clinico.Cliente
                SET Activo = @Activo
                WHERE ClienteId = @ClienteId;

                INSERT INTO auditoria.Bitacora (UsuarioId, Accion, Tabla, RegistroId, Detalle)
                VALUES (@UsuarioEjecutorId, N'UPDATE', N'clinico.Cliente', @ClienteId,
                        N'Activo=' + CAST(@Activo AS NVARCHAR(1)));
            END
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

CREATE OR ALTER PROCEDURE clinico.usp_Cliente_ObtenerPorId
    @ClienteId INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT ClienteId, Nombre, Apellido, Telefono, Correo, Direccion, Activo
    FROM clinico.Cliente
    WHERE ClienteId = @ClienteId;
END
GO

-- Busca por nombre completo, teléfono o correo. Sin texto = lista los primeros 100.
-- Los comodines (%, _, [) que escriba el usuario se buscan como texto literal.
CREATE OR ALTER PROCEDURE clinico.usp_Cliente_Buscar
    @Texto       NVARCHAR(200) = NULL,
    @SoloActivos BIT = 1
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Patron NVARCHAR(410);

    SET @SoloActivos = ISNULL(@SoloActivos, 1);
    SET @Texto = NULLIF(LTRIM(RTRIM(@Texto)), N'');

    IF LEN(@Texto) > 100
        THROW 50001, N'El texto de búsqueda no puede superar los 100 caracteres.', 1;

    IF @Texto IS NOT NULL
        SET @Patron = N'%'
                    + REPLACE(REPLACE(REPLACE(REPLACE(@Texto,
                          N'\', N'\\'), N'%', N'\%'), N'_', N'\_'), N'[', N'\[')
                    + N'%';

    SELECT TOP (100)
           ClienteId, Nombre, Apellido, Telefono, Correo, Direccion, Activo
    FROM clinico.Cliente
    WHERE (@SoloActivos = 0 OR Activo = 1)
      AND (   @Patron IS NULL
           OR Nombre + N' ' + Apellido LIKE @Patron ESCAPE N'\'
           OR Telefono LIKE @Patron ESCAPE N'\'
           OR Correo   LIKE @Patron ESCAPE N'\')
    ORDER BY Apellido, Nombre;
END
GO
