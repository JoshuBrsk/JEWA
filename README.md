# Veterinaria JEWA

Aplicación web ASP.NET Core MVC para la gestión de una clínica veterinaria.

## Requisitos

- .NET 10 SDK
- Acceso a la base de datos SQL Server alojada en MonsterASP.NET

## Ejecución local

Desde la carpeta del repositorio:

```bash
dotnet restore .\VeterinariaJEWA.slnx
dotnet run --project .\VeterinariaJEWA\VeterinariaJEWA.csproj
```

## Base de datos

La base de datos utilizada por la aplicación ya se encuentra creada y alojada en MonsterASP.NET.

Si es necesario consultar o modificar la estructura, procedimientos almacenados o datos del sistema, debe iniciarse sesión en la plataforma MonsterASP.NET con las credenciales correspondientes.

La carpeta:

```text
VeterinariaJEWA/DB
```

contiene los scripts SQL relacionados con la base de datos del proyecto.

## Despliegue

La aplicación web y la base de datos SQL Server se encuentran alojadas en MonsterASP.NET.

URL de acceso:

<http://jewa.runasp.net/Usuarios>
