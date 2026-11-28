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
