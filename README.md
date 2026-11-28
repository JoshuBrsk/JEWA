# Veterinaria JEWA

Aplicación web ASP.NET Core MVC para la gestión de una clínica veterinaria.

## Manual de uso

### Iniciar sesión

1. Abrir la dirección de la aplicación.
2. Introducir el usuario o correo electrónico.
3. Introducir la contraseña.
4. Presionar **Iniciar sesión**.
5. Acceder al menú principal.

### Registrar un cliente

1. Abrir el módulo **Clientes**.
2. Seleccionar **Nuevo** o **Crear**.
3. Completar los datos solicitados.
4. Guardar el registro.

### Registrar una mascota

1. Abrir el módulo **Mascotas**.
2. Seleccionar **Nueva mascota**.
3. Elegir al propietario.
4. Completar el nombre, especie, raza y demás datos.
5. Guardar la información.

### Agendar una cita

1. Abrir el módulo **Citas**.
2. Seleccionar **Nueva cita**.
3. Seleccionar el cliente y la mascota.
4. Seleccionar el veterinario.
5. Indicar fecha, hora y motivo de la consulta.
6. Guardar la cita.

### Registrar una consulta

1. Abrir el módulo **Consultas**.
2. Buscar la mascota atendida.
3. Completar la información clínica.
4. Agregar el diagnóstico y tratamiento.
5. Registrar los medicamentos utilizados.
6. Guardar la consulta.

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

### URL de acceso

<http://jewa.runasp.net>

## Tecnologías utilizadas

- **C#**: lógica de la aplicación.
- **ASP.NET Core MVC 10**: estructura de la aplicación web.
- **Razor**: generación de las páginas HTML.
- **Bootstrap**: diseño adaptable y componentes visuales.
- **CSS**: estilos personalizados.
- **JavaScript**: comportamiento interactivo en el cliente.
- **SQL Server**: almacenamiento de la información.
- **T-SQL**: creación de tablas, consultas y procedimientos almacenados.
- **ADO.NET**: acceso a datos y ejecución de comandos SQL.
- **BCrypt**: protección y almacenamiento seguro de contraseñas.
- **Bootstrap Icons**: iconografía de la interfaz.
- **MonsterASP.NET**: alojamiento de la aplicación y la base de datos.
