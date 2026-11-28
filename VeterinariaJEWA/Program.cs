using Microsoft.AspNetCore.Authentication.Cookies;
using Microsoft.AspNetCore.Authorization;
using JEWA.Web.Data;


var builder = WebApplication.CreateBuilder(args);

builder.Services.AddControllersWithViews();

// Acceso a datos (ADO.NET)
builder.Services.AddScoped<MascotaRepository>();
builder.Services.AddScoped<CatalogoRepository>();
builder.Services.AddSingleton<ConexionDb>();
builder.Services.AddScoped<UsuarioRepository>();
builder.Services.AddScoped<ClienteRepository>();
builder.Services.AddScoped<RolRepository>();
builder.Services.AddTransient<SeedInicial>();
builder.Services.AddScoped<ConsultaRepository>();
builder.Services.AddScoped<CitaRepository>();
builder.Services.AddScoped<MedicamentoRepository>();


// Inicio de sesión con cookie (sin Identity ni Entity Framework)
builder.Services
    .AddAuthentication(CookieAuthenticationDefaults.AuthenticationScheme)
    .AddCookie(opciones =>
    {
        opciones.LoginPath = "/Account/Login";
        opciones.AccessDeniedPath = "/Account/AccesoDenegado";
        opciones.ExpireTimeSpan = TimeSpan.FromHours(8);
        opciones.SlidingExpiration = true;
    });

// Todo el sitio exige sesión, salvo lo marcado con [AllowAnonymous]
builder.Services.AddAuthorization(opciones =>
{
    opciones.FallbackPolicy = new AuthorizationPolicyBuilder()
        .RequireAuthenticatedUser()
        .Build();
});

var app = builder.Build();

// Crea el usuario administrador la primera vez
using (var scope = app.Services.CreateScope())
{
    scope.ServiceProvider.GetRequiredService<SeedInicial>().Ejecutar();
}

if (!app.Environment.IsDevelopment())
{
    app.UseExceptionHandler("/Home/Error");
    app.UseHsts();
}



app.UseHttpsRedirection();
app.UseStaticFiles();
app.UseRouting();

app.UseAuthentication();
app.UseAuthorization();

app.MapControllerRoute(
    name: "default",
    pattern: "{controller=Home}/{action=Index}/{id?}");

app.Run();

