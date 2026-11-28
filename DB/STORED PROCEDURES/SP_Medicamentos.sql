-- =====================================================================
-- Veterinaria JEWA - Procedimientos almacenados: Medicamentos
-- Ejecutar completo en SSMS (se puede ejecutar más de una vez).
-- Mismas convenciones: 50001 inválido / 50002 no existe / 50003 duplicado.
-- =====================================================================
USE db83536;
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
