# Veterinaria JEWA

Aplicación web ASP.NET Core MVC para la gestión de una clínica veterinaria.

## Requisitos

- .NET 10 SDK
- SQL Server con el esquema y los procedimientos almacenados que necesita la aplicación

## Configuración local

La cadena de conexión no se guarda en el repositorio. Configúrala con .NET User Secrets desde la carpeta del proyecto:

```powershell
dotnet user-secrets set "ConnectionStrings:Default" "<cadena de conexión de SQL Server>" --project .\VeterinariaJEWA\VeterinariaJEWA.csproj
```

Para un entorno desplegado, configura la variable de entorno `ConnectionStrings__Default` con la cadena de conexión del servidor. No publiques credenciales ni archivos de perfiles de publicación.

## Ejecutar

Desde la carpeta del repositorio:

```powershell
dotnet restore .\VeterinariaJEWA.slnx
dotnet run --project .\VeterinariaJEWA\VeterinariaJEWA.csproj
```

Antes de usar la aplicación, prepara la base de datos con los scripts SQL correspondientes. `VeterinariaJEWA/SQL/Citas_y_Medicamentos.sql` crea los procedimientos de citas y medicamentos; verifica que el catálogo seleccionado por el script coincida con la base a la que apunta la cadena de conexión.
