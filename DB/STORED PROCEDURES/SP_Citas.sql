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
