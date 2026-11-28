-- =====================================================================
-- Veterinaria JEWA - Creación de tablas (SQL Server 2022)
-- Versión simple. Ejecutar completo en SSMS (una sola vez).
-- =====================================================================

IF DB_ID('VeterinariaJEWA') IS NULL CREATE DATABASE VeterinariaJEWA;
GO
USE db83536;
GO

-- ---------------------------------------------------------------------
-- ESQUEMAS
-- ---------------------------------------------------------------------
IF SCHEMA_ID('seguridad')  IS NULL EXEC('CREATE SCHEMA seguridad');
IF SCHEMA_ID('catalogo')   IS NULL EXEC('CREATE SCHEMA catalogo');
IF SCHEMA_ID('inventario') IS NULL EXEC('CREATE SCHEMA inventario');
IF SCHEMA_ID('clinico')    IS NULL EXEC('CREATE SCHEMA clinico');
IF SCHEMA_ID('auditoria')  IS NULL EXEC('CREATE SCHEMA auditoria');
GO

-- ---------------------------------------------------------------------
-- SEGURIDAD (usuarios, roles y permisos)
-- ---------------------------------------------------------------------
CREATE TABLE seguridad.Rol (
    RolId   INT IDENTITY(1,1) PRIMARY KEY,
    Nombre  NVARCHAR(50) NOT NULL UNIQUE
);

CREATE TABLE seguridad.Permiso (
    PermisoId INT IDENTITY(1,1) PRIMARY KEY,
    Nombre    NVARCHAR(100) NOT NULL UNIQUE
);

CREATE TABLE seguridad.RolPermiso (
    RolId     INT NOT NULL REFERENCES seguridad.Rol(RolId),
    PermisoId INT NOT NULL REFERENCES seguridad.Permiso(PermisoId),
    PRIMARY KEY (RolId, PermisoId)
);

CREATE TABLE seguridad.Usuario (
    UsuarioId      INT IDENTITY(1,1) PRIMARY KEY,
    RolId          INT NOT NULL REFERENCES seguridad.Rol(RolId),
    NombreUsuario  NVARCHAR(50)  NOT NULL UNIQUE,
    Correo         NVARCHAR(100) NOT NULL UNIQUE,
    ContrasenaHash NVARCHAR(255) NOT NULL,
    Activo         BIT NOT NULL DEFAULT 1
);

-- ---------------------------------------------------------------------
-- CATÁLOGOS
-- ---------------------------------------------------------------------
CREATE TABLE catalogo.Especie (
    EspecieId INT IDENTITY(1,1) PRIMARY KEY,
    Nombre    NVARCHAR(50) NOT NULL UNIQUE
);

CREATE TABLE catalogo.Raza (
    RazaId    INT IDENTITY(1,1) PRIMARY KEY,
    EspecieId INT NOT NULL REFERENCES catalogo.Especie(EspecieId),
    Nombre    NVARCHAR(50) NOT NULL,
    UNIQUE (EspecieId, Nombre)
);

CREATE TABLE catalogo.EstadoCita (
    EstadoCitaId INT IDENTITY(1,1) PRIMARY KEY,
    Nombre       NVARCHAR(50) NOT NULL UNIQUE
);

CREATE TABLE catalogo.TipoCita (
    TipoCitaId INT IDENTITY(1,1) PRIMARY KEY,
    Nombre     NVARCHAR(50) NOT NULL UNIQUE
);

-- ---------------------------------------------------------------------
-- INVENTARIO (proveedores, productos y compras)
-- Los medicamentos son productos con EsMedicamento = 1
-- ---------------------------------------------------------------------
CREATE TABLE inventario.Proveedor (
    ProveedorId INT IDENTITY(1,1) PRIMARY KEY,
    Nombre      NVARCHAR(100) NOT NULL,
    Telefono    NVARCHAR(20)  NULL,
    Correo      NVARCHAR(100) NULL,
    Activo      BIT NOT NULL DEFAULT 1
);

CREATE TABLE inventario.Producto (
    ProductoId    INT IDENTITY(1,1) PRIMARY KEY,
    Nombre        NVARCHAR(100) NOT NULL,
    EsMedicamento BIT NOT NULL DEFAULT 0,
    Stock         INT NOT NULL DEFAULT 0 CHECK (Stock >= 0),
    StockMinimo   INT NOT NULL DEFAULT 0,
    Precio        DECIMAL(10,2) NOT NULL DEFAULT 0 CHECK (Precio >= 0),
    Activo        BIT NOT NULL DEFAULT 1
);

CREATE TABLE inventario.Compra (
    CompraId    INT IDENTITY(1,1) PRIMARY KEY,
    ProveedorId INT NOT NULL REFERENCES inventario.Proveedor(ProveedorId),
    Fecha       DATE NOT NULL DEFAULT CAST(SYSDATETIME() AS DATE),
    Total       DECIMAL(10,2) NOT NULL DEFAULT 0
);

CREATE TABLE inventario.CompraDetalle (
    CompraDetalleId INT IDENTITY(1,1) PRIMARY KEY,
    CompraId        INT NOT NULL REFERENCES inventario.Compra(CompraId),
    ProductoId      INT NOT NULL REFERENCES inventario.Producto(ProductoId),
    Cantidad        INT NOT NULL CHECK (Cantidad > 0),
    PrecioUnitario  DECIMAL(10,2) NOT NULL CHECK (PrecioUnitario >= 0)
);

CREATE TABLE inventario.Movimiento (
    MovimientoId INT IDENTITY(1,1) PRIMARY KEY,
    ProductoId   INT NOT NULL REFERENCES inventario.Producto(ProductoId),
    Tipo         CHAR(1) NOT NULL CHECK (Tipo IN ('E','S')),   -- E = entrada, S = salida
    Cantidad     INT NOT NULL CHECK (Cantidad > 0),
    Fecha        DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
    Motivo       NVARCHAR(200) NULL
);

-- ---------------------------------------------------------------------
-- CLÍNICO (clientes, mascotas, personal, citas y expediente)
-- ---------------------------------------------------------------------
CREATE TABLE clinico.Cliente (
    ClienteId INT IDENTITY(1,1) PRIMARY KEY,
    Nombre    NVARCHAR(100) NOT NULL,
    Apellido  NVARCHAR(100) NOT NULL,
    Telefono  NVARCHAR(20)  NOT NULL,
    Correo    NVARCHAR(100) NULL,
    Direccion NVARCHAR(200) NULL,
    Activo    BIT NOT NULL DEFAULT 1
);

CREATE TABLE clinico.Mascota (
    MascotaId       INT IDENTITY(1,1) PRIMARY KEY,
    ClienteId       INT NOT NULL REFERENCES clinico.Cliente(ClienteId),
    RazaId          INT NOT NULL REFERENCES catalogo.Raza(RazaId),
    Nombre          NVARCHAR(50) NOT NULL,
    Sexo            CHAR(1) NOT NULL CHECK (Sexo IN ('M','H')),
    FechaNacimiento DATE NULL,
    Activo          BIT NOT NULL DEFAULT 1
);

-- Veterinarios y recepcionistas en una sola tabla
CREATE TABLE clinico.Personal (
    PersonalId INT IDENTITY(1,1) PRIMARY KEY,
    UsuarioId  INT NULL REFERENCES seguridad.Usuario(UsuarioId),
    Nombre     NVARCHAR(100) NOT NULL,
    Apellido   NVARCHAR(100) NOT NULL,
    Telefono   NVARCHAR(20)  NULL,
    Cargo      NVARCHAR(20)  NOT NULL CHECK (Cargo IN ('Veterinario','Recepcionista')),
    Activo     BIT NOT NULL DEFAULT 1
);

CREATE TABLE clinico.Cita (
    CitaId        INT IDENTITY(1,1) PRIMARY KEY,
    MascotaId     INT NOT NULL REFERENCES clinico.Mascota(MascotaId),
    VeterinarioId INT NOT NULL REFERENCES clinico.Personal(PersonalId),
    TipoCitaId    INT NOT NULL REFERENCES catalogo.TipoCita(TipoCitaId),
    EstadoCitaId  INT NOT NULL REFERENCES catalogo.EstadoCita(EstadoCitaId),
    FechaHora     DATETIME2 NOT NULL,
    Motivo        NVARCHAR(200) NULL
);

CREATE TABLE clinico.Consulta (
    ConsultaId    INT IDENTITY(1,1) PRIMARY KEY,
    CitaId        INT NULL REFERENCES clinico.Cita(CitaId),   -- NULL si fue sin cita
    MascotaId     INT NOT NULL REFERENCES clinico.Mascota(MascotaId),
    VeterinarioId INT NOT NULL REFERENCES clinico.Personal(PersonalId),
    Fecha         DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
    Motivo        NVARCHAR(200) NOT NULL,
    Observaciones NVARCHAR(500) NULL
);

CREATE TABLE clinico.Diagnostico (
    DiagnosticoId INT IDENTITY(1,1) PRIMARY KEY,
    ConsultaId    INT NOT NULL REFERENCES clinico.Consulta(ConsultaId),
    Descripcion   NVARCHAR(500) NOT NULL
);

CREATE TABLE clinico.Tratamiento (
    TratamientoId INT IDENTITY(1,1) PRIMARY KEY,
    ConsultaId    INT NOT NULL REFERENCES clinico.Consulta(ConsultaId),
    Descripcion   NVARCHAR(500) NOT NULL
);

CREATE TABLE clinico.TratamientoMedicamento (
    TratamientoId INT NOT NULL REFERENCES clinico.Tratamiento(TratamientoId),
    ProductoId    INT NOT NULL REFERENCES inventario.Producto(ProductoId),
    Cantidad      INT NOT NULL CHECK (Cantidad > 0),   -- unidades entregadas (se descuentan del Stock)
    Dosis         NVARCHAR(100) NOT NULL,
    Frecuencia    NVARCHAR(100) NULL,
    PRIMARY KEY (TratamientoId, ProductoId)
);

CREATE TABLE clinico.Vacuna (
    VacunaId        INT IDENTITY(1,1) PRIMARY KEY,
    MascotaId       INT NOT NULL REFERENCES clinico.Mascota(MascotaId),
    VeterinarioId   INT NOT NULL REFERENCES clinico.Personal(PersonalId),
    Nombre          NVARCHAR(100) NOT NULL,
    FechaAplicacion DATE NOT NULL,
    ProximaDosis    DATE NULL
);

-- Peso y signos vitales tomados en cada consulta
CREATE TABLE clinico.SignosVitales (
    SignosVitalesId        INT IDENTITY(1,1) PRIMARY KEY,
    ConsultaId             INT NOT NULL UNIQUE REFERENCES clinico.Consulta(ConsultaId),
    PesoKg                 DECIMAL(5,2) NULL,
    TemperaturaC           DECIMAL(4,1) NULL,
    FrecuenciaCardiaca     INT NULL,
    FrecuenciaRespiratoria INT NULL
);

-- ---------------------------------------------------------------------
-- AUDITORÍA
-- ---------------------------------------------------------------------
CREATE TABLE auditoria.Bitacora (
    BitacoraId INT IDENTITY(1,1) PRIMARY KEY,
    UsuarioId  INT NULL REFERENCES seguridad.Usuario(UsuarioId),
    Accion     NVARCHAR(50)  NOT NULL,      -- INSERT, UPDATE, DELETE, LOGIN...
    Tabla      NVARCHAR(100) NOT NULL,
    RegistroId INT NULL,
    Detalle    NVARCHAR(500) NULL,
    Fecha      DATETIME2 NOT NULL DEFAULT SYSDATETIME()
);
GO

-- ---------------------------------------------------------------------
-- ÍNDICES (búsquedas frecuentes y llaves foráneas)
-- ---------------------------------------------------------------------

-- seguridad
CREATE INDEX IX_Usuario_RolId                    ON seguridad.Usuario(RolId);
CREATE INDEX IX_RolPermiso_PermisoId             ON seguridad.RolPermiso(PermisoId);

-- inventario
CREATE INDEX IX_Compra_ProveedorId               ON inventario.Compra(ProveedorId);
CREATE INDEX IX_CompraDetalle_CompraId           ON inventario.CompraDetalle(CompraId);
CREATE INDEX IX_CompraDetalle_ProductoId         ON inventario.CompraDetalle(ProductoId);
CREATE INDEX IX_Movimiento_ProductoId            ON inventario.Movimiento(ProductoId);

-- clinico
CREATE INDEX IX_Mascota_ClienteId                ON clinico.Mascota(ClienteId);
CREATE INDEX IX_Mascota_RazaId                   ON clinico.Mascota(RazaId);
CREATE INDEX IX_Personal_UsuarioId               ON clinico.Personal(UsuarioId);
CREATE INDEX IX_Cita_MascotaId                   ON clinico.Cita(MascotaId);
CREATE INDEX IX_Cita_VeterinarioId_FechaHora     ON clinico.Cita(VeterinarioId, FechaHora);
CREATE INDEX IX_Consulta_CitaId                  ON clinico.Consulta(CitaId);
CREATE INDEX IX_Consulta_MascotaId               ON clinico.Consulta(MascotaId);
CREATE INDEX IX_Consulta_VeterinarioId           ON clinico.Consulta(VeterinarioId);
CREATE INDEX IX_Diagnostico_ConsultaId           ON clinico.Diagnostico(ConsultaId);
CREATE INDEX IX_Tratamiento_ConsultaId           ON clinico.Tratamiento(ConsultaId);
CREATE INDEX IX_TratamientoMedicamento_ProductoId ON clinico.TratamientoMedicamento(ProductoId);
CREATE INDEX IX_Vacuna_MascotaId                 ON clinico.Vacuna(MascotaId);
CREATE INDEX IX_Vacuna_VeterinarioId             ON clinico.Vacuna(VeterinarioId);

-- auditoria
CREATE INDEX IX_Bitacora_UsuarioId               ON auditoria.Bitacora(UsuarioId);
GO


-- =====================================================================
-- Veterinaria JEWA - Procedimientos almacenados: Seguridad y Clientes
-- SQL Server 2022 | Pensado para consumirse desde C# con Dapper
-- Requiere haber ejecutado antes Veterinaria_JEWA_Tablas.sql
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
--     (el usuario logueado, desde C#) y registran en auditoria.Bitacora
--     dentro de la misma transacción. Si la bitácora falla, se revierte todo.
--   * La contraseña NUNCA llega en texto plano: C# genera el hash
--     (BCrypt / PBKDF2) y el SP solo lo guarda.
-- =====================================================================
--
-- PLANTILLA BASE
--
-- CREATE OR ALTER PROCEDURE esquema.usp_Entidad_Accion
--     @Param INT
-- AS
-- BEGIN
--     SET NOCOUNT ON;
--     SET XACT_ABORT ON;
--     BEGIN TRY
--         -- 1. Validaciones:  THROW 50001, N'mensaje', 1;
--         BEGIN TRANSACTION;
--             -- 2. Lógica
--         COMMIT TRANSACTION;
--     END TRY
--     BEGIN CATCH
--         IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
--         THROW;
--     END CATCH
-- END
-- =====================================================================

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

-- =====================================================================
-- Veterinaria JEWA - Procedimientos almacenados: Mascotas y catálogos
-- Mismas convenciones que el script de Seguridad y Clientes:
--   usp_Entidad_Accion, parámetros de texto más anchos que la columna,
--   errores 50001 (inválido) / 50002 (no existe) / 50003 (duplicado),
--   bitácora dentro de la misma transacción con @UsuarioEjecutorId.
-- Requiere: tablas, SP de Seguridad y Clientes, y datos iniciales (razas).
-- =====================================================================
-- REGLAS DE NEGOCIO
--   * Una mascota pertenece a un cliente ACTIVO. El dueño no se cambia al editar.
--   * Duplicado (50003): mismo cliente + mismo nombre + misma raza.
--   * Sexo: 'M' (macho) o 'H' (hembra).
--   * Fecha de nacimiento (opcional): no puede ser futura ni de hace más de 40 años.
--   * No se puede reactivar una mascota si su cliente está inactivo.
--   * clinico.Mascota no tiene índices únicos, por eso el CATCH no traduce 2601/2627.
-- =====================================================================

USE VeterinariaJEWA;
GO

-- =====================================================================
-- CATÁLOGOS (para los desplegables del formulario)
-- =====================================================================

CREATE OR ALTER PROCEDURE catalogo.usp_Especie_Listar
AS
BEGIN
    SET NOCOUNT ON;

    SELECT EspecieId, Nombre
    FROM catalogo.Especie
    ORDER BY Nombre;
END
GO

-- Sin @EspecieId devuelve todas las razas (sirve para filtrar en pantalla por especie)
CREATE OR ALTER PROCEDURE catalogo.usp_Raza_Listar
    @EspecieId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    SELECT RazaId, EspecieId, Nombre
    FROM catalogo.Raza
    WHERE (@EspecieId IS NULL OR EspecieId = @EspecieId)
    ORDER BY Nombre;
END
GO

-- =====================================================================
-- MASCOTAS (alta, edición, baja y búsqueda)
-- =====================================================================

CREATE OR ALTER PROCEDURE clinico.usp_Mascota_Crear
    @ClienteId       INT,
    @RazaId          INT,
    @Nombre          NVARCHAR(100),
    @Sexo            NVARCHAR(10),
    @FechaNacimiento DATE = NULL,
    @UsuarioEjecutorId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        DECLARE @Id INT, @ClienteActivo BIT;

        SET @Nombre = LTRIM(RTRIM(@Nombre));
        SET @Sexo   = UPPER(LTRIM(RTRIM(@Sexo)));

        -- Datos
        IF @ClienteId IS NULL
            THROW 50001, N'El cliente es obligatorio.', 1;
        IF @RazaId IS NULL
            THROW 50001, N'La raza es obligatoria.', 1;
        IF ISNULL(@Nombre, N'') = N''
            THROW 50001, N'El nombre de la mascota es obligatorio.', 1;
        IF LEN(@Nombre) < 2 OR LEN(@Nombre) > 50
            THROW 50001, N'El nombre de la mascota debe tener entre 2 y 50 caracteres.', 1;
        IF @Nombre LIKE N'%[^a-zA-ZáéíóúÁÉÍÓÚàèìòùÀÈÌÒÙäëïöüÄËÏÖÜñÑçÇ0-9 ''.-]%'
            THROW 50001, N'El nombre de la mascota solo admite letras, números, espacios, apóstrofo, punto y guion.', 1;
        IF ISNULL(@Sexo, N'') NOT IN (N'M', N'H')
            THROW 50001, N'El sexo debe ser M (macho) o H (hembra).', 1;
        IF @FechaNacimiento > CAST(SYSDATETIME() AS DATE)
            THROW 50001, N'La fecha de nacimiento no puede ser futura.', 1;
        IF @FechaNacimiento < DATEADD(YEAR, -40, CAST(SYSDATETIME() AS DATE))
            THROW 50001, N'La fecha de nacimiento no es válida (más de 40 años de antigüedad).', 1;

        BEGIN TRANSACTION;
            IF @UsuarioEjecutorId IS NOT NULL
               AND NOT EXISTS (SELECT 1 FROM seguridad.Usuario
                               WHERE UsuarioId = @UsuarioEjecutorId AND Activo = 1)
                THROW 50002, N'El usuario que ejecuta la acción no existe o está inactivo.', 1;

            SELECT @ClienteActivo = Activo
            FROM clinico.Cliente WITH (UPDLOCK, HOLDLOCK)
            WHERE ClienteId = @ClienteId;

            IF @@ROWCOUNT = 0
                THROW 50002, N'El cliente no existe.', 1;
            IF @ClienteActivo = 0
                THROW 50001, N'El cliente está inactivo. Reactívalo antes de registrarle mascotas.', 1;
            IF NOT EXISTS (SELECT 1 FROM catalogo.Raza WHERE RazaId = @RazaId)
                THROW 50002, N'La raza indicada no existe.', 1;
            IF EXISTS (SELECT 1 FROM clinico.Mascota WITH (UPDLOCK, HOLDLOCK)
                       WHERE ClienteId = @ClienteId AND Nombre = @Nombre AND RazaId = @RazaId)
                THROW 50003, N'Este cliente ya tiene una mascota con ese nombre y raza.', 1;

            INSERT INTO clinico.Mascota (ClienteId, RazaId, Nombre, Sexo, FechaNacimiento)
            VALUES (@ClienteId, @RazaId, @Nombre, @Sexo, @FechaNacimiento);

            SET @Id = SCOPE_IDENTITY();

            INSERT INTO auditoria.Bitacora (UsuarioId, Accion, Tabla, RegistroId, Detalle)
            VALUES (@UsuarioEjecutorId, N'INSERT', N'clinico.Mascota', @Id,
                    @Nombre + N' (ClienteId=' + CAST(@ClienteId AS NVARCHAR(10)) + N')');
        COMMIT TRANSACTION;

        SELECT @Id AS MascotaId;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

-- Edita nombre, raza, sexo y fecha de nacimiento (el dueño no cambia)
CREATE OR ALTER PROCEDURE clinico.usp_Mascota_Actualizar
    @MascotaId       INT,
    @RazaId          INT,
    @Nombre          NVARCHAR(100),
    @Sexo            NVARCHAR(10),
    @FechaNacimiento DATE = NULL,
    @UsuarioEjecutorId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        DECLARE @ClienteId INT;

        SET @Nombre = LTRIM(RTRIM(@Nombre));
        SET @Sexo   = UPPER(LTRIM(RTRIM(@Sexo)));

        -- Datos
        IF @MascotaId IS NULL
            THROW 50001, N'La mascota es obligatoria.', 1;
        IF @RazaId IS NULL
            THROW 50001, N'La raza es obligatoria.', 1;
        IF ISNULL(@Nombre, N'') = N''
            THROW 50001, N'El nombre de la mascota es obligatorio.', 1;
        IF LEN(@Nombre) < 2 OR LEN(@Nombre) > 50
            THROW 50001, N'El nombre de la mascota debe tener entre 2 y 50 caracteres.', 1;
        IF @Nombre LIKE N'%[^a-zA-ZáéíóúÁÉÍÓÚàèìòùÀÈÌÒÙäëïöüÄËÏÖÜñÑçÇ0-9 ''.-]%'
            THROW 50001, N'El nombre de la mascota solo admite letras, números, espacios, apóstrofo, punto y guion.', 1;
        IF ISNULL(@Sexo, N'') NOT IN (N'M', N'H')
            THROW 50001, N'El sexo debe ser M (macho) o H (hembra).', 1;
        IF @FechaNacimiento > CAST(SYSDATETIME() AS DATE)
            THROW 50001, N'La fecha de nacimiento no puede ser futura.', 1;
        IF @FechaNacimiento < DATEADD(YEAR, -40, CAST(SYSDATETIME() AS DATE))
            THROW 50001, N'La fecha de nacimiento no es válida (más de 40 años de antigüedad).', 1;

        BEGIN TRANSACTION;
            IF @UsuarioEjecutorId IS NOT NULL
               AND NOT EXISTS (SELECT 1 FROM seguridad.Usuario
                               WHERE UsuarioId = @UsuarioEjecutorId AND Activo = 1)
                THROW 50002, N'El usuario que ejecuta la acción no existe o está inactivo.', 1;

            SELECT @ClienteId = ClienteId
            FROM clinico.Mascota WITH (UPDLOCK, HOLDLOCK)
            WHERE MascotaId = @MascotaId;

            IF @@ROWCOUNT = 0
                THROW 50002, N'La mascota no existe.', 1;
            IF NOT EXISTS (SELECT 1 FROM catalogo.Raza WHERE RazaId = @RazaId)
                THROW 50002, N'La raza indicada no existe.', 1;
            IF EXISTS (SELECT 1 FROM clinico.Mascota WITH (UPDLOCK, HOLDLOCK)
                       WHERE ClienteId = @ClienteId AND Nombre = @Nombre AND RazaId = @RazaId
                         AND MascotaId <> @MascotaId)
                THROW 50003, N'Este cliente ya tiene otra mascota con ese nombre y raza.', 1;

            UPDATE clinico.Mascota
            SET RazaId          = @RazaId,
                Nombre          = @Nombre,
                Sexo            = @Sexo,
                FechaNacimiento = @FechaNacimiento
            WHERE MascotaId = @MascotaId;

            INSERT INTO auditoria.Bitacora (UsuarioId, Accion, Tabla, RegistroId, Detalle)
            VALUES (@UsuarioEjecutorId, N'UPDATE', N'clinico.Mascota', @MascotaId,
                    @Nombre + N' (ClienteId=' + CAST(@ClienteId AS NVARCHAR(10)) + N')');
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
-- No permite reactivar una mascota cuyo cliente está inactivo.
CREATE OR ALTER PROCEDURE clinico.usp_Mascota_CambiarEstado
    @MascotaId INT,
    @Activo    BIT,
    @UsuarioEjecutorId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        DECLARE @ActivoActual BIT, @ClienteActivo BIT;

        -- Datos
        IF @MascotaId IS NULL
            THROW 50001, N'La mascota es obligatoria.', 1;
        IF @Activo IS NULL
            THROW 50001, N'El estado es obligatorio.', 1;

        BEGIN TRANSACTION;
            IF @UsuarioEjecutorId IS NOT NULL
               AND NOT EXISTS (SELECT 1 FROM seguridad.Usuario
                               WHERE UsuarioId = @UsuarioEjecutorId AND Activo = 1)
                THROW 50002, N'El usuario que ejecuta la acción no existe o está inactivo.', 1;

            SELECT @ActivoActual = m.Activo,
                   @ClienteActivo = c.Activo
            FROM clinico.Mascota AS m WITH (UPDLOCK, HOLDLOCK)
            INNER JOIN clinico.Cliente AS c ON c.ClienteId = m.ClienteId
            WHERE m.MascotaId = @MascotaId;

            IF @@ROWCOUNT = 0
                THROW 50002, N'La mascota no existe.', 1;

            IF @ActivoActual <> @Activo
            BEGIN
                IF @Activo = 1 AND @ClienteActivo = 0
                    THROW 50001, N'No se puede reactivar la mascota porque su cliente está inactivo.', 1;

                UPDATE clinico.Mascota
                SET Activo = @Activo
                WHERE MascotaId = @MascotaId;

                INSERT INTO auditoria.Bitacora (UsuarioId, Accion, Tabla, RegistroId, Detalle)
                VALUES (@UsuarioEjecutorId, N'UPDATE', N'clinico.Mascota', @MascotaId,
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

CREATE OR ALTER PROCEDURE clinico.usp_Mascota_ObtenerPorId
    @MascotaId INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT m.MascotaId, m.ClienteId,
           c.Nombre + N' ' + c.Apellido AS Cliente,
           m.RazaId, r.Nombre AS Raza,
           r.EspecieId, e.Nombre AS Especie,
           m.Nombre, m.Sexo, m.FechaNacimiento, m.Activo
    FROM clinico.Mascota m
    INNER JOIN clinico.Cliente c ON c.ClienteId = m.ClienteId
    INNER JOIN catalogo.Raza r   ON r.RazaId = m.RazaId
    INNER JOIN catalogo.Especie e ON e.EspecieId = r.EspecieId
    WHERE m.MascotaId = @MascotaId;
END
GO

-- Busca por nombre de la mascota, nombre completo del cliente, raza o especie.
-- @ClienteId (opcional) limita el resultado a las mascotas de ese cliente.
-- Sin texto = lista las primeras 100. Los comodines (%, _, [) se buscan como texto literal.
CREATE OR ALTER PROCEDURE clinico.usp_Mascota_Buscar
    @Texto       NVARCHAR(200) = NULL,
    @SoloActivos BIT = 1,
    @ClienteId   INT = NULL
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
           m.MascotaId, m.ClienteId,
           c.Nombre + N' ' + c.Apellido AS Cliente,
           m.RazaId, r.Nombre AS Raza,
           r.EspecieId, e.Nombre AS Especie,
           m.Nombre, m.Sexo, m.FechaNacimiento, m.Activo
    FROM clinico.Mascota m
    INNER JOIN clinico.Cliente c ON c.ClienteId = m.ClienteId
    INNER JOIN catalogo.Raza r   ON r.RazaId = m.RazaId
    INNER JOIN catalogo.Especie e ON e.EspecieId = r.EspecieId
    WHERE (@SoloActivos = 0 OR m.Activo = 1)
      AND (@ClienteId IS NULL OR m.ClienteId = @ClienteId)
      AND (   @Patron IS NULL
           OR m.Nombre LIKE @Patron ESCAPE N'\'
           OR c.Nombre + N' ' + c.Apellido LIKE @Patron ESCAPE N'\'
           OR r.Nombre LIKE @Patron ESCAPE N'\'
           OR e.Nombre LIKE @Patron ESCAPE N'\')
    ORDER BY m.Nombre, c.Apellido;
END
GO


-- =====================================================================
-- Veterinaria JEWA - Procedimientos almacenados: Consultas
-- Mismas convenciones que Seguridad, Clientes y Mascotas:
--   usp_Entidad_Accion, parámetros de texto más anchos que la columna,
--   errores 50001 (inválido) / 50002 (no existe) / 50003 (duplicado),
--   bitácora dentro de la misma transacción con @UsuarioEjecutorId.
-- Requiere: tablas, SP de Seguridad, Clientes y Mascotas, y datos iniciales.
-- =====================================================================
-- REGLAS DE NEGOCIO
--   * Una consulta es de una mascota ACTIVA y de un veterinario ACTIVO
--     (Personal con Cargo = 'Veterinario'). La fecha es la actual del servidor.
--   * Con @CitaId: la cita debe existir, ser de la misma mascota, no estar
--     cancelada ni tener ya una consulta. Al guardar se marca como 'Atendida'.
--   * Signos vitales (opcionales): peso 0.01-500 kg, temperatura 30-45 °C,
--     frecuencia cardíaca 20-400 lpm, frecuencia respiratoria 5-200 rpm.
--   * usp_Consulta_Crear guarda de una vez la consulta, los signos vitales,
--     un diagnóstico y un tratamiento (todo opcional salvo mascota, veterinario
--     y motivo). Más diagnósticos y tratamientos se agregan con sus propios SP.
--   * Una consulta NO se elimina (historial clínico).
--   * Medicamentos = productos con EsMedicamento = 1 y Activo = 1.
--     Al agregarlos a un tratamiento se DESCUENTA el stock y se registra una
--     salida en inventario.Movimiento; al quitarlos se DEVUELVE el stock.
--     Un tratamiento con medicamentos no se puede eliminar (quítalos primero).
--   * clinico.SignosVitales (ConsultaId) y clinico.TratamientoMedicamento
--     (TratamientoId, ProductoId) tienen índice único: el CATCH traduce 2601/2627.
-- =====================================================================

USE VeterinariaJEWA;
GO

-- =====================================================================
-- APOYO - PERSONAL Y MEDICAMENTOS (para los desplegables)
-- =====================================================================

-- Sin @Cargo lista a todo el personal. Cargos válidos: Veterinario, Recepcionista.
CREATE OR ALTER PROCEDURE clinico.usp_Personal_Listar
    @Cargo       NVARCHAR(40) = NULL,
    @SoloActivos BIT = 1
AS
BEGIN
    SET NOCOUNT ON;

    SET @SoloActivos = ISNULL(@SoloActivos, 1);
    SET @Cargo = NULLIF(LTRIM(RTRIM(@Cargo)), N'');

    IF @Cargo IS NOT NULL AND @Cargo NOT IN (N'Veterinario', N'Recepcionista')
        THROW 50001, N'El cargo debe ser Veterinario o Recepcionista.', 1;

    SELECT PersonalId, UsuarioId, Nombre, Apellido, Telefono, Cargo, Activo
    FROM clinico.Personal
    WHERE (@SoloActivos = 0 OR Activo = 1)
      AND (@Cargo IS NULL OR Cargo = @Cargo)
    ORDER BY Apellido, Nombre;
END
GO

-- Personal activo vinculado a un usuario del sistema (sin filas si no hay vínculo).
-- Sirve para preseleccionar al veterinario que tiene la sesión abierta.
CREATE OR ALTER PROCEDURE clinico.usp_Personal_ObtenerPorUsuario
    @UsuarioId INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT PersonalId, UsuarioId, Nombre, Apellido, Telefono, Cargo, Activo
    FROM clinico.Personal
    WHERE UsuarioId = @UsuarioId
      AND Activo = 1;
END
GO

-- Medicamentos activos con su stock. @SoloConStock = 1 oculta los agotados.
CREATE OR ALTER PROCEDURE inventario.usp_Medicamento_Listar
    @SoloConStock BIT = 0
AS
BEGIN
    SET NOCOUNT ON;

    SET @SoloConStock = ISNULL(@SoloConStock, 0);

    SELECT ProductoId, Nombre, Stock
    FROM inventario.Producto
    WHERE EsMedicamento = 1
      AND Activo = 1
      AND (@SoloConStock = 0 OR Stock > 0)
    ORDER BY Nombre;
END
GO

-- =====================================================================
-- CONSULTAS
-- =====================================================================

-- Registra consulta + signos vitales + un diagnóstico + un tratamiento en una sola transacción.
CREATE OR ALTER PROCEDURE clinico.usp_Consulta_Crear
    @MascotaId              INT,
    @VeterinarioId          INT,
    @Motivo                 NVARCHAR(400),
    @CitaId                 INT = NULL,
    @Observaciones          NVARCHAR(1000) = NULL,
    @PesoKg                 DECIMAL(9,2) = NULL,
    @TemperaturaC           DECIMAL(9,2) = NULL,
    @FrecuenciaCardiaca     INT = NULL,
    @FrecuenciaRespiratoria INT = NULL,
    @Diagnostico            NVARCHAR(1000) = NULL,
    @Tratamiento            NVARCHAR(1000) = NULL,
    @UsuarioEjecutorId      INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        DECLARE @Id INT, @MascotaActiva BIT, @VetCargo NVARCHAR(20), @VetActivo BIT,
                @CitaMascotaId INT, @CitaEstado NVARCHAR(50), @EstadoAtendidaId INT;

        SET @Motivo        = LTRIM(RTRIM(@Motivo));
        SET @Observaciones = NULLIF(LTRIM(RTRIM(@Observaciones)), N'');
        SET @Diagnostico   = NULLIF(LTRIM(RTRIM(@Diagnostico)), N'');
        SET @Tratamiento   = NULLIF(LTRIM(RTRIM(@Tratamiento)), N'');

        -- Datos
        IF @MascotaId IS NULL
            THROW 50001, N'La mascota es obligatoria.', 1;
        IF @VeterinarioId IS NULL
            THROW 50001, N'El veterinario es obligatorio.', 1;
        IF ISNULL(@Motivo, N'') = N''
            THROW 50001, N'El motivo de la consulta es obligatorio.', 1;
        IF LEN(@Motivo) < 3 OR LEN(@Motivo) > 200
            THROW 50001, N'El motivo debe tener entre 3 y 200 caracteres.', 1;
        IF @Motivo LIKE N'%[' + NCHAR(9) + NCHAR(10) + NCHAR(13) + N']%'
            THROW 50001, N'El motivo no puede tener tabulaciones ni saltos de línea.', 1;
        IF LEN(@Observaciones) > 500
            THROW 50001, N'Las observaciones no pueden superar los 500 caracteres.', 1;
        IF @PesoKg IS NOT NULL AND (@PesoKg <= 0 OR @PesoKg > 500)
            THROW 50001, N'El peso debe estar entre 0.01 y 500 kg.', 1;
        IF @TemperaturaC IS NOT NULL AND (@TemperaturaC < 30 OR @TemperaturaC > 45)
            THROW 50001, N'La temperatura debe estar entre 30 y 45 °C.', 1;
        IF @FrecuenciaCardiaca IS NOT NULL AND (@FrecuenciaCardiaca < 20 OR @FrecuenciaCardiaca > 400)
            THROW 50001, N'La frecuencia cardíaca debe estar entre 20 y 400 latidos por minuto.', 1;
        IF @FrecuenciaRespiratoria IS NOT NULL AND (@FrecuenciaRespiratoria < 5 OR @FrecuenciaRespiratoria > 200)
            THROW 50001, N'La frecuencia respiratoria debe estar entre 5 y 200 respiraciones por minuto.', 1;
        IF @Diagnostico IS NOT NULL AND (LEN(@Diagnostico) < 3 OR LEN(@Diagnostico) > 500)
            THROW 50001, N'El diagnóstico debe tener entre 3 y 500 caracteres.', 1;
        IF @Tratamiento IS NOT NULL AND (LEN(@Tratamiento) < 3 OR LEN(@Tratamiento) > 500)
            THROW 50001, N'El tratamiento debe tener entre 3 y 500 caracteres.', 1;

        BEGIN TRANSACTION;
            IF @UsuarioEjecutorId IS NOT NULL
               AND NOT EXISTS (SELECT 1 FROM seguridad.Usuario
                               WHERE UsuarioId = @UsuarioEjecutorId AND Activo = 1)
                THROW 50002, N'El usuario que ejecuta la acción no existe o está inactivo.', 1;

            SELECT @MascotaActiva = Activo
            FROM clinico.Mascota WITH (UPDLOCK, HOLDLOCK)
            WHERE MascotaId = @MascotaId;

            IF @@ROWCOUNT = 0
                THROW 50002, N'La mascota no existe.', 1;
            IF @MascotaActiva = 0
                THROW 50001, N'La mascota está inactiva. Reactívala antes de registrar una consulta.', 1;

            SELECT @VetCargo = Cargo, @VetActivo = Activo
            FROM clinico.Personal
            WHERE PersonalId = @VeterinarioId;

            IF @@ROWCOUNT = 0
                THROW 50002, N'El veterinario no existe.', 1;
            IF @VetCargo <> N'Veterinario'
                THROW 50001, N'La persona indicada no es veterinario.', 1;
            IF @VetActivo = 0
                THROW 50001, N'El veterinario está inactivo.', 1;

            -- Cita (opcional): se valida y se marca como atendida
            IF @CitaId IS NOT NULL
            BEGIN
                SELECT @CitaMascotaId = ci.MascotaId, @CitaEstado = e.Nombre
                FROM clinico.Cita AS ci WITH (UPDLOCK, HOLDLOCK)
                INNER JOIN catalogo.EstadoCita AS e ON e.EstadoCitaId = ci.EstadoCitaId
                WHERE ci.CitaId = @CitaId;

                IF @@ROWCOUNT = 0
                    THROW 50002, N'La cita no existe.', 1;
                IF @CitaMascotaId <> @MascotaId
                    THROW 50001, N'La cita no corresponde a esa mascota.', 1;
                IF @CitaEstado = N'Cancelada'
                    THROW 50001, N'La cita está cancelada.', 1;
                IF EXISTS (SELECT 1 FROM clinico.Consulta WITH (UPDLOCK, HOLDLOCK)
                           WHERE CitaId = @CitaId)
                    THROW 50003, N'Esa cita ya tiene una consulta registrada.', 1;

                SELECT @EstadoAtendidaId = EstadoCitaId
                FROM catalogo.EstadoCita
                WHERE Nombre = N'Atendida';

                IF @EstadoAtendidaId IS NULL
                    THROW 50002, N'Falta el estado «Atendida» en el catálogo de estados de cita.', 1;

                UPDATE clinico.Cita
                SET EstadoCitaId = @EstadoAtendidaId
                WHERE CitaId = @CitaId;

                INSERT INTO auditoria.Bitacora (UsuarioId, Accion, Tabla, RegistroId, Detalle)
                VALUES (@UsuarioEjecutorId, N'UPDATE', N'clinico.Cita', @CitaId, N'Estado=Atendida');
            END

            INSERT INTO clinico.Consulta (CitaId, MascotaId, VeterinarioId, Motivo, Observaciones)
            VALUES (@CitaId, @MascotaId, @VeterinarioId, @Motivo, @Observaciones);

            SET @Id = SCOPE_IDENTITY();

            IF @PesoKg IS NOT NULL OR @TemperaturaC IS NOT NULL
               OR @FrecuenciaCardiaca IS NOT NULL OR @FrecuenciaRespiratoria IS NOT NULL
                INSERT INTO clinico.SignosVitales (ConsultaId, PesoKg, TemperaturaC, FrecuenciaCardiaca, FrecuenciaRespiratoria)
                VALUES (@Id, @PesoKg, @TemperaturaC, @FrecuenciaCardiaca, @FrecuenciaRespiratoria);

            IF @Diagnostico IS NOT NULL
                INSERT INTO clinico.Diagnostico (ConsultaId, Descripcion)
                VALUES (@Id, @Diagnostico);

            IF @Tratamiento IS NOT NULL
                INSERT INTO clinico.Tratamiento (ConsultaId, Descripcion)
                VALUES (@Id, @Tratamiento);

            INSERT INTO auditoria.Bitacora (UsuarioId, Accion, Tabla, RegistroId, Detalle)
            VALUES (@UsuarioEjecutorId, N'INSERT', N'clinico.Consulta', @Id,
                    N'MascotaId=' + CAST(@MascotaId AS NVARCHAR(10))
                    + N', VeterinarioId=' + CAST(@VeterinarioId AS NVARCHAR(10)));
        COMMIT TRANSACTION;

        SELECT @Id AS ConsultaId;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        IF ERROR_NUMBER() IN (2601, 2627)
            THROW 50003, N'La consulta ya tiene signos vitales registrados.', 1;
        THROW;
    END CATCH
END
GO

-- Edita motivo, observaciones y signos vitales (mascota, veterinario y cita no cambian).
-- Si los cuatro signos vitales llegan vacíos, se borra el registro de signos vitales.
CREATE OR ALTER PROCEDURE clinico.usp_Consulta_Actualizar
    @ConsultaId             INT,
    @Motivo                 NVARCHAR(400),
    @Observaciones          NVARCHAR(1000) = NULL,
    @PesoKg                 DECIMAL(9,2) = NULL,
    @TemperaturaC           DECIMAL(9,2) = NULL,
    @FrecuenciaCardiaca     INT = NULL,
    @FrecuenciaRespiratoria INT = NULL,
    @UsuarioEjecutorId      INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        SET @Motivo        = LTRIM(RTRIM(@Motivo));
        SET @Observaciones = NULLIF(LTRIM(RTRIM(@Observaciones)), N'');

        -- Datos
        IF @ConsultaId IS NULL
            THROW 50001, N'La consulta es obligatoria.', 1;
        IF ISNULL(@Motivo, N'') = N''
            THROW 50001, N'El motivo de la consulta es obligatorio.', 1;
        IF LEN(@Motivo) < 3 OR LEN(@Motivo) > 200
            THROW 50001, N'El motivo debe tener entre 3 y 200 caracteres.', 1;
        IF @Motivo LIKE N'%[' + NCHAR(9) + NCHAR(10) + NCHAR(13) + N']%'
            THROW 50001, N'El motivo no puede tener tabulaciones ni saltos de línea.', 1;
        IF LEN(@Observaciones) > 500
            THROW 50001, N'Las observaciones no pueden superar los 500 caracteres.', 1;
        IF @PesoKg IS NOT NULL AND (@PesoKg <= 0 OR @PesoKg > 500)
            THROW 50001, N'El peso debe estar entre 0.01 y 500 kg.', 1;
        IF @TemperaturaC IS NOT NULL AND (@TemperaturaC < 30 OR @TemperaturaC > 45)
            THROW 50001, N'La temperatura debe estar entre 30 y 45 °C.', 1;
        IF @FrecuenciaCardiaca IS NOT NULL AND (@FrecuenciaCardiaca < 20 OR @FrecuenciaCardiaca > 400)
            THROW 50001, N'La frecuencia cardíaca debe estar entre 20 y 400 latidos por minuto.', 1;
        IF @FrecuenciaRespiratoria IS NOT NULL AND (@FrecuenciaRespiratoria < 5 OR @FrecuenciaRespiratoria > 200)
            THROW 50001, N'La frecuencia respiratoria debe estar entre 5 y 200 respiraciones por minuto.', 1;

        BEGIN TRANSACTION;
            IF @UsuarioEjecutorId IS NOT NULL
               AND NOT EXISTS (SELECT 1 FROM seguridad.Usuario
                               WHERE UsuarioId = @UsuarioEjecutorId AND Activo = 1)
                THROW 50002, N'El usuario que ejecuta la acción no existe o está inactivo.', 1;
            IF NOT EXISTS (SELECT 1 FROM clinico.Consulta WITH (UPDLOCK, HOLDLOCK)
                           WHERE ConsultaId = @ConsultaId)
                THROW 50002, N'La consulta no existe.', 1;

            UPDATE clinico.Consulta
            SET Motivo        = @Motivo,
                Observaciones = @Observaciones
            WHERE ConsultaId = @ConsultaId;

            IF @PesoKg IS NULL AND @TemperaturaC IS NULL
               AND @FrecuenciaCardiaca IS NULL AND @FrecuenciaRespiratoria IS NULL
            BEGIN
                DELETE FROM clinico.SignosVitales
                WHERE ConsultaId = @ConsultaId;
            END
            ELSE IF EXISTS (SELECT 1 FROM clinico.SignosVitales WITH (UPDLOCK, HOLDLOCK)
                            WHERE ConsultaId = @ConsultaId)
            BEGIN
                UPDATE clinico.SignosVitales
                SET PesoKg                 = @PesoKg,
                    TemperaturaC           = @TemperaturaC,
                    FrecuenciaCardiaca     = @FrecuenciaCardiaca,
                    FrecuenciaRespiratoria = @FrecuenciaRespiratoria
                WHERE ConsultaId = @ConsultaId;
            END
            ELSE
            BEGIN
                INSERT INTO clinico.SignosVitales (ConsultaId, PesoKg, TemperaturaC, FrecuenciaCardiaca, FrecuenciaRespiratoria)
                VALUES (@ConsultaId, @PesoKg, @TemperaturaC, @FrecuenciaCardiaca, @FrecuenciaRespiratoria);
            END

            INSERT INTO auditoria.Bitacora (UsuarioId, Accion, Tabla, RegistroId, Detalle)
            VALUES (@UsuarioEjecutorId, N'UPDATE', N'clinico.Consulta', @ConsultaId, @Motivo);
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        IF ERROR_NUMBER() IN (2601, 2627)
            THROW 50003, N'La consulta ya tiene signos vitales registrados.', 1;
        THROW;
    END CATCH
END
GO

-- Devuelve 4 conjuntos de resultados, en este orden:
--   1. Cabecera de la consulta con mascota, dueño, veterinario y signos vitales
--      (sin filas si la consulta no existe)
--   2. Diagnósticos
--   3. Tratamientos
--   4. Medicamentos de los tratamientos (con nombre del producto)
CREATE OR ALTER PROCEDURE clinico.usp_Consulta_ObtenerPorId
    @ConsultaId INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT c.ConsultaId, c.CitaId,
           c.MascotaId, m.Nombre AS Mascota,
           m.ClienteId, cl.Nombre + N' ' + cl.Apellido AS Cliente,
           e.Nombre AS Especie, r.Nombre AS Raza,
           c.VeterinarioId, p.Nombre + N' ' + p.Apellido AS Veterinario,
           c.Fecha, c.Motivo, c.Observaciones,
           sv.PesoKg, sv.TemperaturaC, sv.FrecuenciaCardiaca, sv.FrecuenciaRespiratoria
    FROM clinico.Consulta c
    INNER JOIN clinico.Mascota  m  ON m.MascotaId  = c.MascotaId
    INNER JOIN clinico.Cliente  cl ON cl.ClienteId = m.ClienteId
    INNER JOIN catalogo.Raza    r  ON r.RazaId     = m.RazaId
    INNER JOIN catalogo.Especie e  ON e.EspecieId  = r.EspecieId
    INNER JOIN clinico.Personal p  ON p.PersonalId = c.VeterinarioId
    LEFT  JOIN clinico.SignosVitales sv ON sv.ConsultaId = c.ConsultaId
    WHERE c.ConsultaId = @ConsultaId;

    SELECT DiagnosticoId, ConsultaId, Descripcion
    FROM clinico.Diagnostico
    WHERE ConsultaId = @ConsultaId
    ORDER BY DiagnosticoId;

    SELECT TratamientoId, ConsultaId, Descripcion
    FROM clinico.Tratamiento
    WHERE ConsultaId = @ConsultaId
    ORDER BY TratamientoId;

    SELECT tm.TratamientoId, tm.ProductoId, pr.Nombre AS Producto,
           tm.Cantidad, tm.Dosis, tm.Frecuencia
    FROM clinico.TratamientoMedicamento tm
    INNER JOIN clinico.Tratamiento t  ON t.TratamientoId = tm.TratamientoId
    INNER JOIN inventario.Producto pr ON pr.ProductoId   = tm.ProductoId
    WHERE t.ConsultaId = @ConsultaId
    ORDER BY tm.TratamientoId, pr.Nombre;
END
GO

-- Lista consultas, de la más reciente a la más antigua (primeras 100).
-- Todos los filtros son opcionales. @MascotaId devuelve el historial de esa mascota.
-- @Hasta incluye el día completo. Busca en mascota, dueño, veterinario y motivo.
-- Los comodines (%, _, [) que escriba el usuario se buscan como texto literal.
CREATE OR ALTER PROCEDURE clinico.usp_Consulta_Buscar
    @Texto         NVARCHAR(200) = NULL,
    @Desde         DATE = NULL,
    @Hasta         DATE = NULL,
    @MascotaId     INT = NULL,
    @VeterinarioId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Patron NVARCHAR(410);

    SET @Texto = NULLIF(LTRIM(RTRIM(@Texto)), N'');

    IF LEN(@Texto) > 100
        THROW 50001, N'El texto de búsqueda no puede superar los 100 caracteres.', 1;
    IF @Desde IS NOT NULL AND @Hasta IS NOT NULL AND @Desde > @Hasta
        THROW 50001, N'La fecha «desde» no puede ser posterior a la fecha «hasta».', 1;

    IF @Texto IS NOT NULL
        SET @Patron = N'%'
                    + REPLACE(REPLACE(REPLACE(REPLACE(@Texto,
                          N'\', N'\\'), N'%', N'\%'), N'_', N'\_'), N'[', N'\[')
                    + N'%';

    SELECT TOP (100)
           c.ConsultaId, c.Fecha, c.CitaId,
           c.MascotaId, m.Nombre AS Mascota,
           m.ClienteId, cl.Nombre + N' ' + cl.Apellido AS Cliente,
           c.VeterinarioId, p.Nombre + N' ' + p.Apellido AS Veterinario,
           c.Motivo,
           (SELECT TOP (1) d.Descripcion
            FROM clinico.Diagnostico d
            WHERE d.ConsultaId = c.ConsultaId
            ORDER BY d.DiagnosticoId) AS Diagnostico
    FROM clinico.Consulta c
    INNER JOIN clinico.Mascota  m  ON m.MascotaId  = c.MascotaId
    INNER JOIN clinico.Cliente  cl ON cl.ClienteId = m.ClienteId
    INNER JOIN clinico.Personal p  ON p.PersonalId = c.VeterinarioId
    WHERE (@Desde IS NULL OR c.Fecha >= @Desde)
      AND (@Hasta IS NULL OR c.Fecha < DATEADD(DAY, 1, @Hasta))
      AND (@MascotaId IS NULL OR c.MascotaId = @MascotaId)
      AND (@VeterinarioId IS NULL OR c.VeterinarioId = @VeterinarioId)
      AND (   @Patron IS NULL
           OR m.Nombre LIKE @Patron ESCAPE N'\'
           OR cl.Nombre + N' ' + cl.Apellido LIKE @Patron ESCAPE N'\'
           OR p.Nombre + N' ' + p.Apellido LIKE @Patron ESCAPE N'\'
           OR c.Motivo LIKE @Patron ESCAPE N'\')
    ORDER BY c.Fecha DESC, c.ConsultaId DESC;
END
GO

-- =====================================================================
-- DIAGNÓSTICOS
-- =====================================================================

CREATE OR ALTER PROCEDURE clinico.usp_Diagnostico_Agregar
    @ConsultaId  INT,
    @Descripcion NVARCHAR(1000),
    @UsuarioEjecutorId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        DECLARE @Id INT;

        SET @Descripcion = LTRIM(RTRIM(@Descripcion));

        -- Datos
        IF @ConsultaId IS NULL
            THROW 50001, N'La consulta es obligatoria.', 1;
        IF ISNULL(@Descripcion, N'') = N''
            THROW 50001, N'El diagnóstico es obligatorio.', 1;
        IF LEN(@Descripcion) < 3 OR LEN(@Descripcion) > 500
            THROW 50001, N'El diagnóstico debe tener entre 3 y 500 caracteres.', 1;

        BEGIN TRANSACTION;
            IF @UsuarioEjecutorId IS NOT NULL
               AND NOT EXISTS (SELECT 1 FROM seguridad.Usuario
                               WHERE UsuarioId = @UsuarioEjecutorId AND Activo = 1)
                THROW 50002, N'El usuario que ejecuta la acción no existe o está inactivo.', 1;
            IF NOT EXISTS (SELECT 1 FROM clinico.Consulta WITH (UPDLOCK, HOLDLOCK)
                           WHERE ConsultaId = @ConsultaId)
                THROW 50002, N'La consulta no existe.', 1;
            IF EXISTS (SELECT 1 FROM clinico.Diagnostico WITH (UPDLOCK, HOLDLOCK)
                       WHERE ConsultaId = @ConsultaId AND Descripcion = @Descripcion)
                THROW 50003, N'Esta consulta ya tiene ese diagnóstico.', 1;

            INSERT INTO clinico.Diagnostico (ConsultaId, Descripcion)
            VALUES (@ConsultaId, @Descripcion);

            SET @Id = SCOPE_IDENTITY();

            INSERT INTO auditoria.Bitacora (UsuarioId, Accion, Tabla, RegistroId, Detalle)
            VALUES (@UsuarioEjecutorId, N'INSERT', N'clinico.Diagnostico', @Id,
                    N'ConsultaId=' + CAST(@ConsultaId AS NVARCHAR(10)));
        COMMIT TRANSACTION;

        SELECT @Id AS DiagnosticoId;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

CREATE OR ALTER PROCEDURE clinico.usp_Diagnostico_Eliminar
    @DiagnosticoId INT,
    @UsuarioEjecutorId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        DECLARE @ConsultaId INT;

        -- Datos
        IF @DiagnosticoId IS NULL
            THROW 50001, N'El diagnóstico es obligatorio.', 1;

        BEGIN TRANSACTION;
            IF @UsuarioEjecutorId IS NOT NULL
               AND NOT EXISTS (SELECT 1 FROM seguridad.Usuario
                               WHERE UsuarioId = @UsuarioEjecutorId AND Activo = 1)
                THROW 50002, N'El usuario que ejecuta la acción no existe o está inactivo.', 1;

            SELECT @ConsultaId = ConsultaId
            FROM clinico.Diagnostico WITH (UPDLOCK, HOLDLOCK)
            WHERE DiagnosticoId = @DiagnosticoId;

            IF @@ROWCOUNT = 0
                THROW 50002, N'El diagnóstico no existe.', 1;

            DELETE FROM clinico.Diagnostico
            WHERE DiagnosticoId = @DiagnosticoId;

            INSERT INTO auditoria.Bitacora (UsuarioId, Accion, Tabla, RegistroId, Detalle)
            VALUES (@UsuarioEjecutorId, N'DELETE', N'clinico.Diagnostico', @DiagnosticoId,
                    N'ConsultaId=' + CAST(@ConsultaId AS NVARCHAR(10)));
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

-- =====================================================================
-- TRATAMIENTOS
-- =====================================================================

CREATE OR ALTER PROCEDURE clinico.usp_Tratamiento_Agregar
    @ConsultaId  INT,
    @Descripcion NVARCHAR(1000),
    @UsuarioEjecutorId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        DECLARE @Id INT;

        SET @Descripcion = LTRIM(RTRIM(@Descripcion));

        -- Datos
        IF @ConsultaId IS NULL
            THROW 50001, N'La consulta es obligatoria.', 1;
        IF ISNULL(@Descripcion, N'') = N''
            THROW 50001, N'El tratamiento es obligatorio.', 1;
        IF LEN(@Descripcion) < 3 OR LEN(@Descripcion) > 500
            THROW 50001, N'El tratamiento debe tener entre 3 y 500 caracteres.', 1;

        BEGIN TRANSACTION;
            IF @UsuarioEjecutorId IS NOT NULL
               AND NOT EXISTS (SELECT 1 FROM seguridad.Usuario
                               WHERE UsuarioId = @UsuarioEjecutorId AND Activo = 1)
                THROW 50002, N'El usuario que ejecuta la acción no existe o está inactivo.', 1;
            IF NOT EXISTS (SELECT 1 FROM clinico.Consulta WITH (UPDLOCK, HOLDLOCK)
                           WHERE ConsultaId = @ConsultaId)
                THROW 50002, N'La consulta no existe.', 1;
            IF EXISTS (SELECT 1 FROM clinico.Tratamiento WITH (UPDLOCK, HOLDLOCK)
                       WHERE ConsultaId = @ConsultaId AND Descripcion = @Descripcion)
                THROW 50003, N'Esta consulta ya tiene ese tratamiento.', 1;

            INSERT INTO clinico.Tratamiento (ConsultaId, Descripcion)
            VALUES (@ConsultaId, @Descripcion);

            SET @Id = SCOPE_IDENTITY();

            INSERT INTO auditoria.Bitacora (UsuarioId, Accion, Tabla, RegistroId, Detalle)
            VALUES (@UsuarioEjecutorId, N'INSERT', N'clinico.Tratamiento', @Id,
                    N'ConsultaId=' + CAST(@ConsultaId AS NVARCHAR(10)));
        COMMIT TRANSACTION;

        SELECT @Id AS TratamientoId;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

-- No elimina un tratamiento que tenga medicamentos: hay que quitarlos antes
-- para que el stock vuelva al inventario.
CREATE OR ALTER PROCEDURE clinico.usp_Tratamiento_Eliminar
    @TratamientoId INT,
    @UsuarioEjecutorId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        DECLARE @ConsultaId INT;

        -- Datos
        IF @TratamientoId IS NULL
            THROW 50001, N'El tratamiento es obligatorio.', 1;

        BEGIN TRANSACTION;
            IF @UsuarioEjecutorId IS NOT NULL
               AND NOT EXISTS (SELECT 1 FROM seguridad.Usuario
                               WHERE UsuarioId = @UsuarioEjecutorId AND Activo = 1)
                THROW 50002, N'El usuario que ejecuta la acción no existe o está inactivo.', 1;

            SELECT @ConsultaId = ConsultaId
            FROM clinico.Tratamiento WITH (UPDLOCK, HOLDLOCK)
            WHERE TratamientoId = @TratamientoId;

            IF @@ROWCOUNT = 0
                THROW 50002, N'El tratamiento no existe.', 1;
            IF EXISTS (SELECT 1 FROM clinico.TratamientoMedicamento WITH (UPDLOCK, HOLDLOCK)
                       WHERE TratamientoId = @TratamientoId)
                THROW 50001, N'El tratamiento tiene medicamentos. Quítalos primero para devolver el stock.', 1;

            DELETE FROM clinico.Tratamiento
            WHERE TratamientoId = @TratamientoId;

            INSERT INTO auditoria.Bitacora (UsuarioId, Accion, Tabla, RegistroId, Detalle)
            VALUES (@UsuarioEjecutorId, N'DELETE', N'clinico.Tratamiento', @TratamientoId,
                    N'ConsultaId=' + CAST(@ConsultaId AS NVARCHAR(10)));
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

-- =====================================================================
-- MEDICAMENTOS DEL TRATAMIENTO (descuentan y devuelven stock)
-- =====================================================================

-- Agrega un medicamento al tratamiento y descuenta @Cantidad del stock.
-- Registra una salida ('S') en inventario.Movimiento.
CREATE OR ALTER PROCEDURE clinico.usp_Tratamiento_AgregarMedicamento
    @TratamientoId INT,
    @ProductoId    INT,
    @Cantidad      INT,
    @Dosis         NVARCHAR(200),
    @Frecuencia    NVARCHAR(200) = NULL,
    @UsuarioEjecutorId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        DECLARE @ConsultaId INT, @Stock INT, @ProductoActivo BIT, @EsMedicamento BIT,
                @ProductoNombre NVARCHAR(100), @Mensaje NVARCHAR(200);

        SET @Dosis      = LTRIM(RTRIM(@Dosis));
        SET @Frecuencia = NULLIF(LTRIM(RTRIM(@Frecuencia)), N'');

        -- Datos
        IF @TratamientoId IS NULL
            THROW 50001, N'El tratamiento es obligatorio.', 1;
        IF @ProductoId IS NULL
            THROW 50001, N'El medicamento es obligatorio.', 1;
        IF @Cantidad IS NULL OR @Cantidad < 1 OR @Cantidad > 1000
            THROW 50001, N'La cantidad debe estar entre 1 y 1000 unidades.', 1;
        IF ISNULL(@Dosis, N'') = N''
            THROW 50001, N'La dosis es obligatoria.', 1;
        IF LEN(@Dosis) > 100
            THROW 50001, N'La dosis no puede superar los 100 caracteres.', 1;
        IF LEN(@Frecuencia) > 100
            THROW 50001, N'La frecuencia no puede superar los 100 caracteres.', 1;

        BEGIN TRANSACTION;
            IF @UsuarioEjecutorId IS NOT NULL
               AND NOT EXISTS (SELECT 1 FROM seguridad.Usuario
                               WHERE UsuarioId = @UsuarioEjecutorId AND Activo = 1)
                THROW 50002, N'El usuario que ejecuta la acción no existe o está inactivo.', 1;

            SELECT @ConsultaId = ConsultaId
            FROM clinico.Tratamiento WITH (UPDLOCK, HOLDLOCK)
            WHERE TratamientoId = @TratamientoId;

            IF @@ROWCOUNT = 0
                THROW 50002, N'El tratamiento no existe.', 1;

            SELECT @Stock = Stock, @ProductoActivo = Activo,
                   @EsMedicamento = EsMedicamento, @ProductoNombre = Nombre
            FROM inventario.Producto WITH (UPDLOCK, HOLDLOCK)
            WHERE ProductoId = @ProductoId;

            IF @@ROWCOUNT = 0
                THROW 50002, N'El medicamento no existe.', 1;
            IF @EsMedicamento = 0
                THROW 50001, N'El producto indicado no es un medicamento.', 1;
            IF @ProductoActivo = 0
                THROW 50001, N'El medicamento está inactivo.', 1;
            IF EXISTS (SELECT 1 FROM clinico.TratamientoMedicamento WITH (UPDLOCK, HOLDLOCK)
                       WHERE TratamientoId = @TratamientoId AND ProductoId = @ProductoId)
                THROW 50003, N'Ese medicamento ya está en el tratamiento. Quítalo y agrégalo de nuevo para cambiar la cantidad.', 1;

            IF @Stock < @Cantidad
            BEGIN
                SET @Mensaje = N'Stock insuficiente de ' + @ProductoNombre
                             + N': hay ' + CAST(@Stock AS NVARCHAR(10))
                             + N' y se piden ' + CAST(@Cantidad AS NVARCHAR(10)) + N'.';
                THROW 50001, @Mensaje, 1;
            END

            UPDATE inventario.Producto
            SET Stock = Stock - @Cantidad
            WHERE ProductoId = @ProductoId;

            INSERT INTO clinico.TratamientoMedicamento (TratamientoId, ProductoId, Cantidad, Dosis, Frecuencia)
            VALUES (@TratamientoId, @ProductoId, @Cantidad, @Dosis, @Frecuencia);

            INSERT INTO inventario.Movimiento (ProductoId, Tipo, Cantidad, Motivo)
            VALUES (@ProductoId, 'S', @Cantidad,
                    N'Consulta ' + CAST(@ConsultaId AS NVARCHAR(10))
                    + N', tratamiento ' + CAST(@TratamientoId AS NVARCHAR(10)));

            INSERT INTO auditoria.Bitacora (UsuarioId, Accion, Tabla, RegistroId, Detalle)
            VALUES (@UsuarioEjecutorId, N'INSERT', N'clinico.TratamientoMedicamento', @TratamientoId,
                    @ProductoNombre + N' x' + CAST(@Cantidad AS NVARCHAR(10)));
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        IF ERROR_NUMBER() IN (2601, 2627)
            THROW 50003, N'Ese medicamento ya está en el tratamiento.', 1;
        THROW;
    END CATCH
END
GO

-- Quita el medicamento del tratamiento y devuelve la cantidad al stock.
-- Registra una entrada ('E') en inventario.Movimiento.
CREATE OR ALTER PROCEDURE clinico.usp_Tratamiento_QuitarMedicamento
    @TratamientoId INT,
    @ProductoId    INT,
    @UsuarioEjecutorId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        DECLARE @ConsultaId INT, @Cantidad INT, @ProductoNombre NVARCHAR(100);

        -- Datos
        IF @TratamientoId IS NULL
            THROW 50001, N'El tratamiento es obligatorio.', 1;
        IF @ProductoId IS NULL
            THROW 50001, N'El medicamento es obligatorio.', 1;

        BEGIN TRANSACTION;
            IF @UsuarioEjecutorId IS NOT NULL
               AND NOT EXISTS (SELECT 1 FROM seguridad.Usuario
                               WHERE UsuarioId = @UsuarioEjecutorId AND Activo = 1)
                THROW 50002, N'El usuario que ejecuta la acción no existe o está inactivo.', 1;

            SELECT @Cantidad = Cantidad
            FROM clinico.TratamientoMedicamento WITH (UPDLOCK, HOLDLOCK)
            WHERE TratamientoId = @TratamientoId AND ProductoId = @ProductoId;

            IF @@ROWCOUNT = 0
                THROW 50002, N'Ese medicamento no está en el tratamiento.', 1;

            SELECT @ConsultaId = ConsultaId
            FROM clinico.Tratamiento
            WHERE TratamientoId = @TratamientoId;

            SELECT @ProductoNombre = Nombre
            FROM inventario.Producto WITH (UPDLOCK, HOLDLOCK)
            WHERE ProductoId = @ProductoId;

            DELETE FROM clinico.TratamientoMedicamento
            WHERE TratamientoId = @TratamientoId AND ProductoId = @ProductoId;

            UPDATE inventario.Producto
            SET Stock = Stock + @Cantidad
            WHERE ProductoId = @ProductoId;

            INSERT INTO inventario.Movimiento (ProductoId, Tipo, Cantidad, Motivo)
            VALUES (@ProductoId, 'E', @Cantidad,
                    N'Devolución: consulta ' + CAST(@ConsultaId AS NVARCHAR(10))
                    + N', tratamiento ' + CAST(@TratamientoId AS NVARCHAR(10)));

            INSERT INTO auditoria.Bitacora (UsuarioId, Accion, Tabla, RegistroId, Detalle)
            VALUES (@UsuarioEjecutorId, N'DELETE', N'clinico.TratamientoMedicamento', @TratamientoId,
                    @ProductoNombre + N' x' + CAST(@Cantidad AS NVARCHAR(10)));
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

USE VeterinariaJEWA;


-- Medicamentos de ejemplo
INSERT INTO inventario.Producto (Nombre, EsMedicamento, Stock, StockMinimo, Precio)
VALUES (N'Amoxicilina 250 mg', 1, 50, 10, 5.00),
       (N'Meloxicam 1 mg', 1, 40, 10, 4.50);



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

-- =====================================================================
-- MEDICAMENTOS (inventario.Producto con EsMedicamento = 1)
-- usp_Medicamento_Listar ya existe y no se modifica.
-- =====================================================================
CREATE OR ALTER PROCEDURE inventario.usp_Medicamento_Crear
    @Nombre       NVARCHAR(200),
    @StockInicial INT = 0,
    @StockMinimo  INT = 0,
    @Precio       DECIMAL(12,2),
    @UsuarioEjecutorId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        DECLARE @Id INT;

        SET @Nombre       = LTRIM(RTRIM(@Nombre));
        SET @StockInicial = ISNULL(@StockInicial, 0);
        SET @StockMinimo  = ISNULL(@StockMinimo, 0);

        IF ISNULL(@Nombre, N'') = N''
            THROW 50001, N'El nombre es obligatorio.', 1;
        IF LEN(@Nombre) < 2 OR LEN(@Nombre) > 100
            THROW 50001, N'El nombre debe tener entre 2 y 100 caracteres.', 1;
        IF @Nombre LIKE N'%[' + NCHAR(9) + NCHAR(10) + NCHAR(13) + N']%'
            THROW 50001, N'El nombre contiene caracteres no permitidos.', 1;
        IF @StockInicial < 0 OR @StockInicial > 100000
            THROW 50001, N'El stock inicial debe estar entre 0 y 100000.', 1;
        IF @StockMinimo < 0 OR @StockMinimo > 100000
            THROW 50001, N'El stock mínimo debe estar entre 0 y 100000.', 1;
        IF @Precio IS NULL OR @Precio < 0 OR @Precio > 99999999.99
            THROW 50001, N'El precio es obligatorio y debe estar entre 0 y 99999999.99.', 1;

        BEGIN TRANSACTION;
            IF @UsuarioEjecutorId IS NOT NULL
               AND NOT EXISTS (SELECT 1 FROM seguridad.Usuario
                               WHERE UsuarioId = @UsuarioEjecutorId AND Activo = 1)
                THROW 50002, N'El usuario que ejecuta la acción no existe o está inactivo.', 1;
            IF EXISTS (SELECT 1 FROM inventario.Producto WITH (UPDLOCK, HOLDLOCK)
                       WHERE Nombre = @Nombre AND EsMedicamento = 1)
                THROW 50003, N'Ya existe un medicamento con ese nombre.', 1;

            INSERT INTO inventario.Producto (Nombre, EsMedicamento, Stock, StockMinimo, Precio)
            VALUES (@Nombre, 1, @StockInicial, @StockMinimo, @Precio);

            SET @Id = SCOPE_IDENTITY();

            IF @StockInicial > 0
                INSERT INTO inventario.Movimiento (ProductoId, Tipo, Cantidad, Motivo)
                VALUES (@Id, 'E', @StockInicial, N'Stock inicial');

            INSERT INTO auditoria.Bitacora (UsuarioId, Accion, Tabla, RegistroId, Detalle)
            VALUES (@UsuarioEjecutorId, N'INSERT', N'inventario.Producto', @Id, @Nombre);
        COMMIT TRANSACTION;

        SELECT @Id AS ProductoId;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

-- Edita nombre, stock mínimo y precio (el stock solo cambia con movimientos)
CREATE OR ALTER PROCEDURE inventario.usp_Medicamento_Actualizar
    @ProductoId  INT,
    @Nombre      NVARCHAR(200),
    @StockMinimo INT = 0,
    @Precio      DECIMAL(12,2),
    @UsuarioEjecutorId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        SET @Nombre      = LTRIM(RTRIM(@Nombre));
        SET @StockMinimo = ISNULL(@StockMinimo, 0);

        IF @ProductoId IS NULL
            THROW 50001, N'El medicamento es obligatorio.', 1;
        IF ISNULL(@Nombre, N'') = N''
            THROW 50001, N'El nombre es obligatorio.', 1;
        IF LEN(@Nombre) < 2 OR LEN(@Nombre) > 100
            THROW 50001, N'El nombre debe tener entre 2 y 100 caracteres.', 1;
        IF @Nombre LIKE N'%[' + NCHAR(9) + NCHAR(10) + NCHAR(13) + N']%'
            THROW 50001, N'El nombre contiene caracteres no permitidos.', 1;
        IF @StockMinimo < 0 OR @StockMinimo > 100000
            THROW 50001, N'El stock mínimo debe estar entre 0 y 100000.', 1;
        IF @Precio IS NULL OR @Precio < 0 OR @Precio > 99999999.99
            THROW 50001, N'El precio es obligatorio y debe estar entre 0 y 99999999.99.', 1;

        BEGIN TRANSACTION;
            IF @UsuarioEjecutorId IS NOT NULL
               AND NOT EXISTS (SELECT 1 FROM seguridad.Usuario
                               WHERE UsuarioId = @UsuarioEjecutorId AND Activo = 1)
                THROW 50002, N'El usuario que ejecuta la acción no existe o está inactivo.', 1;
            IF NOT EXISTS (SELECT 1 FROM inventario.Producto WITH (UPDLOCK, HOLDLOCK)
                           WHERE ProductoId = @ProductoId AND EsMedicamento = 1)
                THROW 50002, N'El medicamento no existe.', 1;
            IF EXISTS (SELECT 1 FROM inventario.Producto WITH (UPDLOCK, HOLDLOCK)
                       WHERE Nombre = @Nombre AND EsMedicamento = 1 AND ProductoId <> @ProductoId)
                THROW 50003, N'Ya existe otro medicamento con ese nombre.', 1;

            UPDATE inventario.Producto
            SET Nombre = @Nombre, StockMinimo = @StockMinimo, Precio = @Precio
            WHERE ProductoId = @ProductoId;

            INSERT INTO auditoria.Bitacora (UsuarioId, Accion, Tabla, RegistroId, Detalle)
            VALUES (@UsuarioEjecutorId, N'UPDATE', N'inventario.Producto', @ProductoId, @Nombre);
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

CREATE OR ALTER PROCEDURE inventario.usp_Medicamento_CambiarEstado
    @ProductoId INT,
    @Activo     BIT,
    @UsuarioEjecutorId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        DECLARE @ActivoActual BIT;

        IF @ProductoId IS NULL
            THROW 50001, N'El medicamento es obligatorio.', 1;
        IF @Activo IS NULL
            THROW 50001, N'El estado es obligatorio.', 1;

        BEGIN TRANSACTION;
            IF @UsuarioEjecutorId IS NOT NULL
               AND NOT EXISTS (SELECT 1 FROM seguridad.Usuario
                               WHERE UsuarioId = @UsuarioEjecutorId AND Activo = 1)
                THROW 50002, N'El usuario que ejecuta la acción no existe o está inactivo.', 1;

            SELECT @ActivoActual = Activo
            FROM inventario.Producto WITH (UPDLOCK, HOLDLOCK)
            WHERE ProductoId = @ProductoId AND EsMedicamento = 1;

            IF @@ROWCOUNT = 0
                THROW 50002, N'El medicamento no existe.', 1;

            IF @ActivoActual <> @Activo
            BEGIN
                UPDATE inventario.Producto SET Activo = @Activo WHERE ProductoId = @ProductoId;

                INSERT INTO auditoria.Bitacora (UsuarioId, Accion, Tabla, RegistroId, Detalle)
                VALUES (@UsuarioEjecutorId, N'UPDATE', N'inventario.Producto', @ProductoId,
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

-- Entrada ('E') o salida ('S') manual de stock
CREATE OR ALTER PROCEDURE inventario.usp_Medicamento_AjustarStock
    @ProductoId INT,
    @Tipo       CHAR(1),
    @Cantidad   INT,
    @Motivo     NVARCHAR(400),
    @UsuarioEjecutorId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        DECLARE @Stock INT, @Activo BIT;

        SET @Tipo   = UPPER(@Tipo);
        SET @Motivo = LTRIM(RTRIM(@Motivo));

        IF @ProductoId IS NULL
            THROW 50001, N'El medicamento es obligatorio.', 1;
        IF ISNULL(@Tipo, '') NOT IN ('E', 'S')
            THROW 50001, N'El tipo de movimiento debe ser entrada o salida.', 1;
        IF @Cantidad IS NULL OR @Cantidad < 1 OR @Cantidad > 100000
            THROW 50001, N'La cantidad debe estar entre 1 y 100000.', 1;
        IF ISNULL(@Motivo, N'') = N'' OR LEN(@Motivo) < 3 OR LEN(@Motivo) > 200
            THROW 50001, N'El motivo es obligatorio y debe tener entre 3 y 200 caracteres.', 1;

        BEGIN TRANSACTION;
            IF @UsuarioEjecutorId IS NOT NULL
               AND NOT EXISTS (SELECT 1 FROM seguridad.Usuario
                               WHERE UsuarioId = @UsuarioEjecutorId AND Activo = 1)
                THROW 50002, N'El usuario que ejecuta la acción no existe o está inactivo.', 1;

            SELECT @Stock = Stock, @Activo = Activo
            FROM inventario.Producto WITH (UPDLOCK, HOLDLOCK)
            WHERE ProductoId = @ProductoId AND EsMedicamento = 1;

            IF @@ROWCOUNT = 0
                THROW 50002, N'El medicamento no existe.', 1;
            IF @Activo = 0
                THROW 50001, N'El medicamento está inactivo.', 1;
            IF @Tipo = 'S' AND @Stock < @Cantidad
                THROW 50001, N'Stock insuficiente para esa salida.', 1;
            IF @Tipo = 'E' AND @Stock + @Cantidad > 1000000
                THROW 50001, N'El stock no puede superar 1000000 unidades.', 1;

            UPDATE inventario.Producto
            SET Stock = Stock + CASE WHEN @Tipo = 'E' THEN @Cantidad ELSE -@Cantidad END
            WHERE ProductoId = @ProductoId;

            INSERT INTO inventario.Movimiento (ProductoId, Tipo, Cantidad, Motivo)
            VALUES (@ProductoId, @Tipo, @Cantidad, @Motivo);

            INSERT INTO auditoria.Bitacora (UsuarioId, Accion, Tabla, RegistroId, Detalle)
            VALUES (@UsuarioEjecutorId, N'UPDATE', N'inventario.Producto', @ProductoId,
                    N'Movimiento ' + CAST(@Tipo AS NVARCHAR(1)) + N' x' + CAST(@Cantidad AS NVARCHAR(10)));
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

-- Devuelve 2 conjuntos: el medicamento y sus últimos 20 movimientos
CREATE OR ALTER PROCEDURE inventario.usp_Medicamento_ObtenerPorId
    @ProductoId INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT ProductoId, Nombre, Stock, StockMinimo, Precio, Activo
    FROM inventario.Producto
    WHERE ProductoId = @ProductoId AND EsMedicamento = 1;

    SELECT TOP (20) mv.Fecha, mv.Tipo, mv.Cantidad, mv.Motivo
    FROM inventario.Movimiento mv
    INNER JOIN inventario.Producto p ON p.ProductoId = mv.ProductoId
    WHERE mv.ProductoId = @ProductoId AND p.EsMedicamento = 1
    ORDER BY mv.Fecha DESC, mv.MovimientoId DESC;
END
GO

CREATE OR ALTER PROCEDURE inventario.usp_Medicamento_Buscar
    @Texto         NVARCHAR(200) = NULL,
    @SoloActivos   BIT = 1,
    @SoloStockBajo BIT = 0
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Patron NVARCHAR(410);

    SET @SoloActivos   = ISNULL(@SoloActivos, 1);
    SET @SoloStockBajo = ISNULL(@SoloStockBajo, 0);
    SET @Texto = NULLIF(LTRIM(RTRIM(@Texto)), N'');

    IF LEN(@Texto) > 100
        THROW 50001, N'El texto de búsqueda no puede superar los 100 caracteres.', 1;

    IF @Texto IS NOT NULL
        SET @Patron = N'%'
                    + REPLACE(REPLACE(REPLACE(REPLACE(@Texto,
                          N'\', N'\\'), N'%', N'\%'), N'_', N'\_'), N'[', N'\[')
                    + N'%';

    SELECT TOP (100) ProductoId, Nombre, Stock, StockMinimo, Precio, Activo
    FROM inventario.Producto
    WHERE EsMedicamento = 1
      AND (@SoloActivos = 0 OR Activo = 1)
      AND (@SoloStockBajo = 0 OR Stock <= StockMinimo)
      AND (@Patron IS NULL OR Nombre LIKE @Patron ESCAPE N'\')
    ORDER BY Nombre;
END
GO

-- =====================================================================
-- Veterinaria JEWA - Procedimientos almacenados: Citas
-- Ejecutar completo en SSMS (se puede ejecutar más de una vez).
-- Mismas convenciones: 50001 inválido / 50002 no existe / 50003 duplicado.
-- =====================================================================
USE db83536;
GO

-- ---------------------------------------------------------------------
-- DATOS DE CATÁLOGO (solo inserta lo que falte)
-- ---------------------------------------------------------------------
INSERT INTO catalogo.EstadoCita (Nombre)
SELECT v.Nombre
FROM (VALUES (N'Programada'), (N'Atendida'), (N'Cancelada')) AS v(Nombre)
WHERE NOT EXISTS (SELECT 1 FROM catalogo.EstadoCita e WHERE e.Nombre = v.Nombre);

INSERT INTO catalogo.TipoCita (Nombre)
SELECT v.Nombre
FROM (VALUES (N'Consulta general'), (N'Control'), (N'Vacunación'),
             (N'Desparasitación'), (N'Cirugía'), (N'Urgencia')) AS v(Nombre)
WHERE NOT EXISTS (SELECT 1 FROM catalogo.TipoCita t WHERE t.Nombre = v.Nombre);
GO

-- =====================================================================
-- CITAS
-- Reglas: cada cita ocupa 30 minutos. Ni el veterinario ni la mascota
-- pueden tener otra cita (no cancelada) a menos de 30 minutos.
-- El estado 'Atendida' solo lo pone usp_Consulta_Crear.
-- =====================================================================
CREATE OR ALTER PROCEDURE catalogo.usp_TipoCita_Listar
AS
BEGIN
    SET NOCOUNT ON;
    SELECT TipoCitaId, Nombre FROM catalogo.TipoCita ORDER BY Nombre;
END
GO

CREATE OR ALTER PROCEDURE clinico.usp_Cita_Crear
    @MascotaId     INT,
    @VeterinarioId INT,
    @TipoCitaId    INT,
    @FechaHora     DATETIME2,
    @Motivo        NVARCHAR(400) = NULL,
    @UsuarioEjecutorId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        DECLARE @Id INT, @EstadoId INT;

        SET @Motivo = NULLIF(LTRIM(RTRIM(@Motivo)), N'');
        IF @FechaHora IS NOT NULL
            SET @FechaHora = DATETIME2FROMPARTS(YEAR(@FechaHora), MONTH(@FechaHora), DAY(@FechaHora),
                                 DATEPART(HOUR, @FechaHora), DATEPART(MINUTE, @FechaHora), 0, 0, 0);

        IF @MascotaId IS NULL
            THROW 50001, N'La mascota es obligatoria.', 1;
        IF @VeterinarioId IS NULL
            THROW 50001, N'El veterinario es obligatorio.', 1;
        IF @TipoCitaId IS NULL
            THROW 50001, N'El tipo de cita es obligatorio.', 1;
        IF @FechaHora IS NULL
            THROW 50001, N'La fecha y hora son obligatorias.', 1;
        IF @FechaHora < DATEADD(MINUTE, -5, SYSDATETIME())
            THROW 50001, N'La cita no puede programarse en el pasado.', 1;
        IF @FechaHora > DATEADD(YEAR, 1, SYSDATETIME())
            THROW 50001, N'La cita no puede programarse con más de un año de anticipación.', 1;
        IF LEN(@Motivo) > 200
            THROW 50001, N'El motivo no puede superar los 200 caracteres.', 1;

        BEGIN TRANSACTION;
            IF @UsuarioEjecutorId IS NOT NULL
               AND NOT EXISTS (SELECT 1 FROM seguridad.Usuario
                               WHERE UsuarioId = @UsuarioEjecutorId AND Activo = 1)
                THROW 50002, N'El usuario que ejecuta la acción no existe o está inactivo.', 1;
            IF NOT EXISTS (SELECT 1 FROM clinico.Mascota m
                           INNER JOIN clinico.Cliente c ON c.ClienteId = m.ClienteId
                           WHERE m.MascotaId = @MascotaId AND m.Activo = 1 AND c.Activo = 1)
                THROW 50001, N'La mascota no existe, o ella o su dueño están inactivos.', 1;
            IF NOT EXISTS (SELECT 1 FROM clinico.Personal
                           WHERE PersonalId = @VeterinarioId AND Cargo = N'Veterinario' AND Activo = 1)
                THROW 50001, N'El veterinario no existe o está inactivo.', 1;
            IF NOT EXISTS (SELECT 1 FROM catalogo.TipoCita WHERE TipoCitaId = @TipoCitaId)
                THROW 50002, N'El tipo de cita no existe.', 1;

            IF EXISTS (SELECT 1 FROM clinico.Cita ci WITH (UPDLOCK, HOLDLOCK)
                       INNER JOIN catalogo.EstadoCita e ON e.EstadoCitaId = ci.EstadoCitaId
                       WHERE ci.VeterinarioId = @VeterinarioId
                         AND ci.FechaHora > DATEADD(MINUTE, -30, @FechaHora)
                         AND ci.FechaHora < DATEADD(MINUTE, 30, @FechaHora)
                         AND e.Nombre <> N'Cancelada')
                THROW 50003, N'El veterinario ya tiene una cita en ese horario (cada cita dura 30 minutos).', 1;
            IF EXISTS (SELECT 1 FROM clinico.Cita ci WITH (UPDLOCK, HOLDLOCK)
                       INNER JOIN catalogo.EstadoCita e ON e.EstadoCitaId = ci.EstadoCitaId
                       WHERE ci.MascotaId = @MascotaId
                         AND ci.FechaHora > DATEADD(MINUTE, -30, @FechaHora)
                         AND ci.FechaHora < DATEADD(MINUTE, 30, @FechaHora)
                         AND e.Nombre <> N'Cancelada')
                THROW 50003, N'La mascota ya tiene una cita en ese horario.', 1;

            SELECT @EstadoId = EstadoCitaId FROM catalogo.EstadoCita WHERE Nombre = N'Programada';
            IF @EstadoId IS NULL
                THROW 50002, N'Falta el estado «Programada» en el catálogo.', 1;

            INSERT INTO clinico.Cita (MascotaId, VeterinarioId, TipoCitaId, EstadoCitaId, FechaHora, Motivo)
            VALUES (@MascotaId, @VeterinarioId, @TipoCitaId, @EstadoId, @FechaHora, @Motivo);

            SET @Id = SCOPE_IDENTITY();

            INSERT INTO auditoria.Bitacora (UsuarioId, Accion, Tabla, RegistroId, Detalle)
            VALUES (@UsuarioEjecutorId, N'INSERT', N'clinico.Cita', @Id,
                    N'MascotaId=' + CAST(@MascotaId AS NVARCHAR(10))
                    + N', Fecha=' + CONVERT(NVARCHAR(16), @FechaHora, 120));
        COMMIT TRANSACTION;

        SELECT @Id AS CitaId;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

-- Reprograma o edita una cita pendiente (la mascota no cambia)
CREATE OR ALTER PROCEDURE clinico.usp_Cita_Actualizar
    @CitaId        INT,
    @VeterinarioId INT,
    @TipoCitaId    INT,
    @FechaHora     DATETIME2,
    @Motivo        NVARCHAR(400) = NULL,
    @UsuarioEjecutorId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        DECLARE @MascotaId INT, @Estado NVARCHAR(50), @FechaActual DATETIME2;

        SET @Motivo = NULLIF(LTRIM(RTRIM(@Motivo)), N'');
        IF @FechaHora IS NOT NULL
            SET @FechaHora = DATETIME2FROMPARTS(YEAR(@FechaHora), MONTH(@FechaHora), DAY(@FechaHora),
                                 DATEPART(HOUR, @FechaHora), DATEPART(MINUTE, @FechaHora), 0, 0, 0);

        IF @CitaId IS NULL
            THROW 50001, N'La cita es obligatoria.', 1;
        IF @VeterinarioId IS NULL
            THROW 50001, N'El veterinario es obligatorio.', 1;
        IF @TipoCitaId IS NULL
            THROW 50001, N'El tipo de cita es obligatorio.', 1;
        IF @FechaHora IS NULL
            THROW 50001, N'La fecha y hora son obligatorias.', 1;
        IF LEN(@Motivo) > 200
            THROW 50001, N'El motivo no puede superar los 200 caracteres.', 1;

        BEGIN TRANSACTION;
            IF @UsuarioEjecutorId IS NOT NULL
               AND NOT EXISTS (SELECT 1 FROM seguridad.Usuario
                               WHERE UsuarioId = @UsuarioEjecutorId AND Activo = 1)
                THROW 50002, N'El usuario que ejecuta la acción no existe o está inactivo.', 1;

            SELECT @MascotaId = ci.MascotaId, @Estado = e.Nombre, @FechaActual = ci.FechaHora
            FROM clinico.Cita ci WITH (UPDLOCK, HOLDLOCK)
            INNER JOIN catalogo.EstadoCita e ON e.EstadoCitaId = ci.EstadoCitaId
            WHERE ci.CitaId = @CitaId;

            IF @@ROWCOUNT = 0
                THROW 50002, N'La cita no existe.', 1;
            IF @Estado IN (N'Atendida', N'Cancelada')
               OR EXISTS (SELECT 1 FROM clinico.Consulta WHERE CitaId = @CitaId)
                THROW 50001, N'No se puede editar una cita atendida o cancelada.', 1;
            IF @FechaHora <> @FechaActual AND @FechaHora < DATEADD(MINUTE, -5, SYSDATETIME())
                THROW 50001, N'La cita no puede reprogramarse en el pasado.', 1;
            IF @FechaHora > DATEADD(YEAR, 1, SYSDATETIME())
                THROW 50001, N'La cita no puede programarse con más de un año de anticipación.', 1;
            IF NOT EXISTS (SELECT 1 FROM clinico.Mascota m
                           INNER JOIN clinico.Cliente c ON c.ClienteId = m.ClienteId
                           WHERE m.MascotaId = @MascotaId AND m.Activo = 1 AND c.Activo = 1)
                THROW 50001, N'La mascota o su dueño están inactivos.', 1;
            IF NOT EXISTS (SELECT 1 FROM clinico.Personal
                           WHERE PersonalId = @VeterinarioId AND Cargo = N'Veterinario' AND Activo = 1)
                THROW 50001, N'El veterinario no existe o está inactivo.', 1;
            IF NOT EXISTS (SELECT 1 FROM catalogo.TipoCita WHERE TipoCitaId = @TipoCitaId)
                THROW 50002, N'El tipo de cita no existe.', 1;

            IF EXISTS (SELECT 1 FROM clinico.Cita ci WITH (UPDLOCK, HOLDLOCK)
                       INNER JOIN catalogo.EstadoCita e ON e.EstadoCitaId = ci.EstadoCitaId
                       WHERE ci.VeterinarioId = @VeterinarioId AND ci.CitaId <> @CitaId
                         AND ci.FechaHora > DATEADD(MINUTE, -30, @FechaHora)
                         AND ci.FechaHora < DATEADD(MINUTE, 30, @FechaHora)
                         AND e.Nombre <> N'Cancelada')
                THROW 50003, N'El veterinario ya tiene una cita en ese horario (cada cita dura 30 minutos).', 1;
            IF EXISTS (SELECT 1 FROM clinico.Cita ci WITH (UPDLOCK, HOLDLOCK)
                       INNER JOIN catalogo.EstadoCita e ON e.EstadoCitaId = ci.EstadoCitaId
                       WHERE ci.MascotaId = @MascotaId AND ci.CitaId <> @CitaId
                         AND ci.FechaHora > DATEADD(MINUTE, -30, @FechaHora)
                         AND ci.FechaHora < DATEADD(MINUTE, 30, @FechaHora)
                         AND e.Nombre <> N'Cancelada')
                THROW 50003, N'La mascota ya tiene otra cita en ese horario.', 1;

            UPDATE clinico.Cita
            SET VeterinarioId = @VeterinarioId,
                TipoCitaId    = @TipoCitaId,
                FechaHora     = @FechaHora,
                Motivo        = @Motivo
            WHERE CitaId = @CitaId;

            INSERT INTO auditoria.Bitacora (UsuarioId, Accion, Tabla, RegistroId, Detalle)
            VALUES (@UsuarioEjecutorId, N'UPDATE', N'clinico.Cita', @CitaId,
                    N'Fecha=' + CONVERT(NVARCHAR(16), @FechaHora, 120));
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

-- @Cancelar = 1 cancela; @Cancelar = 0 reactiva una cita cancelada.
CREATE OR ALTER PROCEDURE clinico.usp_Cita_CambiarEstado
    @CitaId   INT,
    @Cancelar BIT,
    @UsuarioEjecutorId INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        DECLARE @Estado NVARCHAR(50), @MascotaId INT, @VeterinarioId INT,
                @FechaHora DATETIME2, @NuevoEstado NVARCHAR(50), @NuevoEstadoId INT;

        IF @CitaId IS NULL
            THROW 50001, N'La cita es obligatoria.', 1;
        IF @Cancelar IS NULL
            THROW 50001, N'La acción es obligatoria.', 1;

        BEGIN TRANSACTION;
            IF @UsuarioEjecutorId IS NOT NULL
               AND NOT EXISTS (SELECT 1 FROM seguridad.Usuario
                               WHERE UsuarioId = @UsuarioEjecutorId AND Activo = 1)
                THROW 50002, N'El usuario que ejecuta la acción no existe o está inactivo.', 1;

            SELECT @Estado = e.Nombre, @MascotaId = ci.MascotaId,
                   @VeterinarioId = ci.VeterinarioId, @FechaHora = ci.FechaHora
            FROM clinico.Cita ci WITH (UPDLOCK, HOLDLOCK)
            INNER JOIN catalogo.EstadoCita e ON e.EstadoCitaId = ci.EstadoCitaId
            WHERE ci.CitaId = @CitaId;

            IF @@ROWCOUNT = 0
                THROW 50002, N'La cita no existe.', 1;
            IF @Estado = N'Atendida' OR EXISTS (SELECT 1 FROM clinico.Consulta WHERE CitaId = @CitaId)
                THROW 50001, N'La cita ya fue atendida y no se puede cambiar.', 1;

            IF @Cancelar = 1 AND @Estado <> N'Cancelada'
                SET @NuevoEstado = N'Cancelada';

            IF @Cancelar = 0 AND @Estado = N'Cancelada'
            BEGIN
                IF @FechaHora < SYSDATETIME()
                    THROW 50001, N'La fecha de la cita ya pasó. Registra una cita nueva.', 1;
                IF NOT EXISTS (SELECT 1 FROM clinico.Mascota m
                               INNER JOIN clinico.Cliente c ON c.ClienteId = m.ClienteId
                               WHERE m.MascotaId = @MascotaId AND m.Activo = 1 AND c.Activo = 1)
                    THROW 50001, N'La mascota o su dueño están inactivos.', 1;
                IF NOT EXISTS (SELECT 1 FROM clinico.Personal
                               WHERE PersonalId = @VeterinarioId AND Cargo = N'Veterinario' AND Activo = 1)
                    THROW 50001, N'El veterinario de la cita está inactivo.', 1;
                IF EXISTS (SELECT 1 FROM clinico.Cita ci WITH (UPDLOCK, HOLDLOCK)
                           INNER JOIN catalogo.EstadoCita e ON e.EstadoCitaId = ci.EstadoCitaId
                           WHERE (ci.VeterinarioId = @VeterinarioId OR ci.MascotaId = @MascotaId)
                             AND ci.CitaId <> @CitaId
                             AND ci.FechaHora > DATEADD(MINUTE, -30, @FechaHora)
                             AND ci.FechaHora < DATEADD(MINUTE, 30, @FechaHora)
                             AND e.Nombre <> N'Cancelada')
                    THROW 50003, N'El horario ya está ocupado. Registra una cita nueva.', 1;
                SET @NuevoEstado = N'Programada';
            END

            IF @NuevoEstado IS NOT NULL
            BEGIN
                SELECT @NuevoEstadoId = EstadoCitaId FROM catalogo.EstadoCita WHERE Nombre = @NuevoEstado;
                IF @NuevoEstadoId IS NULL
                    THROW 50002, N'Falta un estado en el catálogo de estados de cita.', 1;

                UPDATE clinico.Cita SET EstadoCitaId = @NuevoEstadoId WHERE CitaId = @CitaId;

                INSERT INTO auditoria.Bitacora (UsuarioId, Accion, Tabla, RegistroId, Detalle)
                VALUES (@UsuarioEjecutorId, N'UPDATE', N'clinico.Cita', @CitaId, N'Estado=' + @NuevoEstado);
            END
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

CREATE OR ALTER PROCEDURE clinico.usp_Cita_ObtenerPorId
    @CitaId INT
AS
BEGIN
    SET NOCOUNT ON;

    SELECT ci.CitaId, ci.FechaHora, ci.MascotaId, m.Nombre AS Mascota,
           cl.Nombre + N' ' + cl.Apellido AS Cliente, cl.Telefono,
           ci.VeterinarioId, p.Nombre + N' ' + p.Apellido AS Veterinario,
           ci.TipoCitaId, t.Nombre AS Tipo, e.Nombre AS Estado, ci.Motivo,
           (SELECT TOP (1) co.ConsultaId FROM clinico.Consulta co
            WHERE co.CitaId = ci.CitaId) AS ConsultaId
    FROM clinico.Cita ci
    INNER JOIN clinico.Mascota     m  ON m.MascotaId    = ci.MascotaId
    INNER JOIN clinico.Cliente     cl ON cl.ClienteId   = m.ClienteId
    INNER JOIN clinico.Personal    p  ON p.PersonalId   = ci.VeterinarioId
    INNER JOIN catalogo.TipoCita   t  ON t.TipoCitaId   = ci.TipoCitaId
    INNER JOIN catalogo.EstadoCita e  ON e.EstadoCitaId = ci.EstadoCitaId
    WHERE ci.CitaId = @CitaId;
END
GO

-- Primeras 100 citas en orden de fecha. Todos los filtros son opcionales.
CREATE OR ALTER PROCEDURE clinico.usp_Cita_Buscar
    @Texto  NVARCHAR(200) = NULL,
    @Desde  DATE = NULL,
    @Hasta  DATE = NULL,
    @Estado NVARCHAR(50) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Patron NVARCHAR(410);

    SET @Texto  = NULLIF(LTRIM(RTRIM(@Texto)), N'');
    SET @Estado = NULLIF(LTRIM(RTRIM(@Estado)), N'');

    IF LEN(@Texto) > 100
        THROW 50001, N'El texto de búsqueda no puede superar los 100 caracteres.', 1;
    IF @Desde IS NOT NULL AND @Hasta IS NOT NULL AND @Desde > @Hasta
        THROW 50001, N'La fecha «desde» no puede ser posterior a la fecha «hasta».', 1;

    IF @Texto IS NOT NULL
        SET @Patron = N'%'
                    + REPLACE(REPLACE(REPLACE(REPLACE(@Texto,
                          N'\', N'\\'), N'%', N'\%'), N'_', N'\_'), N'[', N'\[')
                    + N'%';

    SELECT TOP (100)
           ci.CitaId, ci.FechaHora, ci.MascotaId, m.Nombre AS Mascota,
           cl.Nombre + N' ' + cl.Apellido AS Cliente, cl.Telefono,
           ci.VeterinarioId, p.Nombre + N' ' + p.Apellido AS Veterinario,
           ci.TipoCitaId, t.Nombre AS Tipo, e.Nombre AS Estado, ci.Motivo,
           (SELECT TOP (1) co.ConsultaId FROM clinico.Consulta co
            WHERE co.CitaId = ci.CitaId) AS ConsultaId
    FROM clinico.Cita ci
    INNER JOIN clinico.Mascota     m  ON m.MascotaId    = ci.MascotaId
    INNER JOIN clinico.Cliente     cl ON cl.ClienteId   = m.ClienteId
    INNER JOIN clinico.Personal    p  ON p.PersonalId   = ci.VeterinarioId
    INNER JOIN catalogo.TipoCita   t  ON t.TipoCitaId   = ci.TipoCitaId
    INNER JOIN catalogo.EstadoCita e  ON e.EstadoCitaId = ci.EstadoCitaId
    WHERE (@Desde IS NULL OR ci.FechaHora >= @Desde)
      AND (@Hasta IS NULL OR ci.FechaHora < DATEADD(DAY, 1, CAST(@Hasta AS DATETIME2)))
      AND (@Estado IS NULL OR e.Nombre = @Estado)
      AND (   @Patron IS NULL
           OR m.Nombre LIKE @Patron ESCAPE N'\'
           OR cl.Nombre + N' ' + cl.Apellido LIKE @Patron ESCAPE N'\'
           OR p.Nombre + N' ' + p.Apellido LIKE @Patron ESCAPE N'\'
           OR ci.Motivo LIKE @Patron ESCAPE N'\')
    ORDER BY ci.FechaHora, ci.CitaId;
END
GO
