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
