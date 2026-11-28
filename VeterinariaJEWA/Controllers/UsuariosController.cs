using System.Security.Claims;
using JEWA.Web.Data;
using JEWA.Web.Models;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Rendering;
using Microsoft.Data.SqlClient;

namespace JEWA.Web.Controllers;

[Authorize(Roles = "Administrador")]
public class UsuariosController : Controller
{
    private readonly UsuarioRepository _usuarios;
    private readonly RolRepository _roles;

    public UsuariosController(UsuarioRepository usuarios, RolRepository roles)
    {
        _usuarios = usuarios;
        _roles = roles;
    }

    // Usuario que tiene la sesión abierta (se guarda en la bitácora)
    private int? UsuarioActualId =>
        int.TryParse(User.FindFirstValue(ClaimTypes.NameIdentifier), out var id) ? id : null;

    // Errores de negocio de los SP: 50001 datos inválidos, 50002 no existe, 50003 duplicado
    private static bool EsErrorDeNegocio(SqlException ex) => ex.Number is 50001 or 50002 or 50003;

    private async Task CargarRolesAsync(UsuarioBaseViewModel vm)
    {
        var roles = await _roles.ListarAsync();
        vm.Roles = roles.Select(r => new SelectListItem(r.Nombre, r.RolId.ToString())).ToList();
    }

    // ---------- Lista con búsqueda ----------

    public async Task<IActionResult> Index(string? texto, bool soloActivos = true)
    {
        var usuarios = await _usuarios.ListarAsync(soloActivos);

        // Son pocos usuarios: la búsqueda se hace aquí, sin tocar el SP
        texto = texto?.Trim();
        if (!string.IsNullOrEmpty(texto))
        {
            usuarios = usuarios
                .Where(u => u.NombreUsuario.Contains(texto, StringComparison.OrdinalIgnoreCase)
                         || u.Correo.Contains(texto, StringComparison.OrdinalIgnoreCase)
                         || u.Rol.Contains(texto, StringComparison.OrdinalIgnoreCase))
                .ToList();
        }

        ViewData["UsuarioActualId"] = UsuarioActualId;
        return View(new UsuarioIndexViewModel
        {
            Texto = texto,
            SoloActivos = soloActivos,
            Usuarios = usuarios
        });
    }

    // ---------- Detalle ----------

    public async Task<IActionResult> Details(int id)
    {
        var usuario = await _usuarios.ObtenerPorIdAsync(id);
        if (usuario is null) return NotFound();

        ViewData["UsuarioActualId"] = UsuarioActualId;
        return View(usuario);
    }

    // ---------- Crear ----------

    [HttpGet]
    public async Task<IActionResult> Create()
    {
        var vm = new UsuarioCrearViewModel();
        await CargarRolesAsync(vm);
        return View(vm);
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> Create(UsuarioCrearViewModel vm)
    {
        if (!ModelState.IsValid)
        {
            await CargarRolesAsync(vm);
            return View(vm);
        }

        try
        {
            // El SP nunca recibe la contraseña: solo el hash
            var hash = BCrypt.Net.BCrypt.HashPassword(vm.Contrasena);

            var id = await _usuarios.CrearAsync(vm.RolId!.Value, vm.NombreUsuario.Trim(),
                                                vm.Correo.Trim(), hash, UsuarioActualId);

            TempData["Exito"] = $"Usuario «{vm.NombreUsuario.Trim()}» creado.";
            return RedirectToAction(nameof(Details), new { id });
        }
        catch (SqlException ex) when (EsErrorDeNegocio(ex))
        {
            ModelState.AddModelError(string.Empty, ex.Message);
            await CargarRolesAsync(vm);
            return View(vm);
        }
    }

    // ---------- Editar (rol y correo) ----------

    [HttpGet]
    public async Task<IActionResult> Edit(int id)
    {
        var usuario = await _usuarios.ObtenerPorIdAsync(id);
        if (usuario is null) return NotFound();

        var vm = new UsuarioEditarViewModel
        {
            UsuarioId = usuario.UsuarioId,
            NombreUsuario = usuario.NombreUsuario,
            Correo = usuario.Correo,
            RolId = usuario.RolId
        };
        await CargarRolesAsync(vm);
        return View(vm);
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> Edit(UsuarioEditarViewModel vm)
    {
        // El nombre de usuario no viene del formulario: se vuelve a leer de la base
        var actual = await _usuarios.ObtenerPorIdAsync(vm.UsuarioId);
        if (actual is null) return NotFound();
        vm.NombreUsuario = actual.NombreUsuario;

        // Evita que el administrador se quite su propio acceso
        if (vm.UsuarioId == UsuarioActualId && vm.RolId != actual.RolId)
            ModelState.AddModelError(nameof(vm.RolId), "No puedes cambiar tu propio rol.");

        if (!ModelState.IsValid)
        {
            await CargarRolesAsync(vm);
            return View(vm);
        }

        try
        {
            await _usuarios.ActualizarAsync(vm.UsuarioId, vm.RolId!.Value, vm.Correo.Trim(), UsuarioActualId);

            TempData["Exito"] = "Usuario actualizado.";
            return RedirectToAction(nameof(Details), new { id = vm.UsuarioId });
        }
        catch (SqlException ex) when (EsErrorDeNegocio(ex))
        {
            ModelState.AddModelError(string.Empty, ex.Message);
            await CargarRolesAsync(vm);
            return View(vm);
        }
    }

    // ---------- Cambiar contraseña (la restablece el administrador) ----------

    [HttpGet]
    public async Task<IActionResult> CambiarContrasena(int id)
    {
        var usuario = await _usuarios.ObtenerPorIdAsync(id);
        if (usuario is null) return NotFound();

        return View(new CambiarContrasenaViewModel
        {
            UsuarioId = usuario.UsuarioId,
            NombreUsuario = usuario.NombreUsuario
        });
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> CambiarContrasena(CambiarContrasenaViewModel vm)
    {
        var usuario = await _usuarios.ObtenerPorIdAsync(vm.UsuarioId);
        if (usuario is null) return NotFound();
        vm.NombreUsuario = usuario.NombreUsuario;

        if (!ModelState.IsValid)
            return View(vm);

        try
        {
            var hash = BCrypt.Net.BCrypt.HashPassword(vm.NuevaContrasena);
            await _usuarios.CambiarContrasenaAsync(vm.UsuarioId, hash, UsuarioActualId);

            TempData["Exito"] = $"Contraseña de «{usuario.NombreUsuario}» actualizada.";
            return RedirectToAction(nameof(Details), new { id = vm.UsuarioId });
        }
        catch (SqlException ex) when (EsErrorDeNegocio(ex))
        {
            ModelState.AddModelError(string.Empty, ex.Message);
            return View(vm);
        }
    }

    // ---------- Desactivar / reactivar ----------

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> CambiarEstado(int id, bool activo)
    {
        try
        {
            // El SP rechaza que un usuario se desactive a sí mismo (50001)
            await _usuarios.CambiarEstadoAsync(id, activo, UsuarioActualId);
            TempData["Exito"] = activo ? "Usuario reactivado." : "Usuario desactivado.";
        }
        catch (SqlException ex) when (EsErrorDeNegocio(ex))
        {
            TempData["Error"] = ex.Message;
        }

        return RedirectToAction(nameof(Index));
    }
}