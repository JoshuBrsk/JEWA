-- =====================================================================
-- Veterinaria JEWA - Procedimientos almacenados: Auditoría
-- Los registros los inserta cada SP de escritura (ver SP_Seguridad_Clientes);
-- =====================================================================

USE VeterinariaJEWA;
GO

-- Todos los filtros son opcionales. @Desde y @Hasta se comparan por día
-- (@Hasta incluye el día completo). Devuelve los 200 registros más recientes.
CREATE OR ALTER PROCEDURE auditoria.usp_Bitacora_Listar
    @Desde     DATE = NULL,
    @Hasta     DATE = NULL,
    @UsuarioId INT = NULL,
    @Tabla     NVARCHAR(100) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    SET @Tabla = NULLIF(LTRIM(RTRIM(@Tabla)), N'');

    SELECT TOP (200)
           b.BitacoraId, b.Fecha, b.UsuarioId, u.NombreUsuario,
           b.Accion, b.Tabla, b.RegistroId, b.Detalle
    FROM auditoria.Bitacora b
    LEFT JOIN seguridad.Usuario u ON u.UsuarioId = b.UsuarioId
    WHERE (@Desde     IS NULL OR b.Fecha >= @Desde)
      AND (@Hasta     IS NULL OR b.Fecha <  DATEADD(DAY, 1, @Hasta))
      AND (@UsuarioId IS NULL OR b.UsuarioId = @UsuarioId)
      AND (@Tabla     IS NULL OR b.Tabla = @Tabla)
    ORDER BY b.Fecha DESC, b.BitacoraId DESC;
END
GO
