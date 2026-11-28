-- =====================================================================
-- Veterinaria JEWA - Creación de tablas (SQL Server 2022)
-- Versión simple. Ejecutar completo en SSMS (una sola vez).
-- =====================================================================

IF DB_ID('VeterinariaJEWA') IS NULL CREATE DATABASE VeterinariaJEWA;
GO
USE VeterinariaJEWA;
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
