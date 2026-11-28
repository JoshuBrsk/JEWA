using System.Security.Claims;
using JEWA.Web.Data;
using JEWA.Web.Models;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Rendering;
using Microsoft.Data.SqlClient;

namespace JEWA.Web.Controllers;

// Ver: todos los roles con sesión. Crear, editar y cambiar estado: Administrador y Recepcionista.
public class MascotasController : Controller
{
    private const string RolesQueEditan = "Administrador,Recepcionista";

    private readonly MascotaRepository _mascotas;
    private readonly CatalogoRepository _catalogos;
    private readonly ClienteRepository _clientes;

    public MascotasController(MascotaRepository mascotas, CatalogoRepository catalogos, ClienteRepository clientes)
    {
        _mascotas = mascotas;
        _catalogos = catalogos;
        _clientes = clientes;
    }

    // Usuario que tiene la sesión abierta (se guarda en la bitácora)
    private int? UsuarioActualId =>
        int.TryParse(User.FindFirstValue(ClaimTypes.NameIdentifier), out var id) ? id : null;

    // Errores de negocio de los SP: 50001 datos inválidos, 50002 no existe, 50003 duplicado
    private static bool EsErrorDeNegocio(SqlException ex) => ex.Number is 50001 or 50002 or 50003;

    // Razas para el desplegable, agrupadas por especie (un <optgroup> por especie)
    private async Task CargarRazasAsync(MascotaBaseViewModel vm)
    {
        var especies = await _catalogos.ListarEspeciesAsync();
        var razas = await _catalogos.ListarRazasAsync();

        // Todas las razas de una especie deben compartir el mismo objeto de grupo
        var grupos = especies.ToDictionary(e => e.EspecieId, e => new SelectListGroup { Name = e.Nombre });

        vm.Razas = razas
            .Where(r => grupos.ContainsKey(r.EspecieId))
            .OrderBy(r => grupos[r.EspecieId].Name)
            .ThenBy(r => r.Nombre)
            .Select(r => new SelectListItem(r.Nombre, r.RazaId.ToString()) { Group = grupos[r.EspecieId] })
            .ToList();
    }

    // Prepara los desplegables de Create. Devuelve false si el cliente fijo no existe.
    private async Task<bool> PrepararCrearAsync(MascotaCrearViewModel vm)
    {
        await CargarRazasAsync(vm);

        if (vm.ClienteFijo)
        {
            var cliente = vm.ClienteId is null ? null : await _clientes.ObtenerPorIdAsync(vm.ClienteId.Value);
            if (cliente is null) return false;

            vm.ClienteNombre = cliente.NombreCompleto;
        }
        else
        {
            // Clientes activos (el SP devuelve hasta 100)
            var clientes = await _clientes.BuscarAsync(null, true);
            vm.Clientes = clientes
                .Select(c => new SelectListItem($"{c.NombreCompleto} · {c.Telefono}", c.ClienteId.ToString()))
                .ToList();
        }

        return true;
    }

    // ---------- Lista con búsqueda ----------

    public async Task<IActionResult> Index(string? texto, bool soloActivos = true)
    {
        var vm = new MascotaIndexViewModel { Texto = texto?.Trim(), SoloActivos = soloActivos };

        try
        {
            vm.Mascotas = await _mascotas.BuscarAsync(vm.Texto, soloActivos);
        }
        catch (SqlException ex) when (EsErrorDeNegocio(ex))
        {
            ModelState.AddModelError(string.Empty, ex.Message);
        }

        return View(vm);
    }

    // ---------- Detalle ----------

    public async Task<IActionResult> Details(int id)
    {
        var mascota = await _mascotas.ObtenerPorIdAsync(id);
        if (mascota is null) return NotFound();

        return View(mascota);
    }

    // ---------- Crear ----------

    // Desde la ficha del cliente llega con ?clienteId=...; desde la lista, sin cliente
    [Authorize(Roles = RolesQueEditan)]
    [HttpGet]
    public async Task<IActionResult> Create(int? clienteId)
    {
        var vm = new MascotaCrearViewModel { ClienteId = clienteId, ClienteFijo = clienteId.HasValue };

        if (!await PrepararCrearAsync(vm)) return NotFound();

        if (vm.ClienteFijo)
        {
            var cliente = await _clientes.ObtenerPorIdAsync(clienteId!.Value);
            if (cliente is { Activo: false })
            {
                TempData["Error"] = "El cliente está inactivo. Reactívalo antes de registrarle mascotas.";
                return RedirectToAction("Details", "Clientes", new { id = clienteId });
            }
        }

        return View(vm);
    }

    [Authorize(Roles = RolesQueEditan)]
    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> Create(MascotaCrearViewModel vm)
    {
        if (!ModelState.IsValid)
        {
            if (!await PrepararCrearAsync(vm)) return NotFound();
            return View(vm);
        }

        try
        {
            var id = await _mascotas.CrearAsync(vm.ClienteId!.Value, vm.RazaId!.Value, vm.Nombre.Trim(),
                                                vm.Sexo, vm.FechaNacimiento, UsuarioActualId);

            TempData["Exito"] = $"Mascota «{vm.Nombre.Trim()}» registrada.";
            return RedirectToAction(nameof(Details), new { id });
        }
        catch (SqlException ex) when (EsErrorDeNegocio(ex))
        {
            ModelState.AddModelError(string.Empty, ex.Message);
            if (!await PrepararCrearAsync(vm)) return NotFound();
            return View(vm);
        }
    }

    // ---------- Editar (el dueño no cambia) ----------

    [Authorize(Roles = RolesQueEditan)]
    [HttpGet]
    public async Task<IActionResult> Edit(int id)
    {
        var mascota = await _mascotas.ObtenerPorIdAsync(id);
        if (mascota is null) return NotFound();

        var vm = new MascotaEditarViewModel
        {
            MascotaId = mascota.MascotaId,
            ClienteNombre = mascota.Cliente,
            Nombre = mascota.Nombre,
            Sexo = mascota.Sexo,
            RazaId = mascota.RazaId,
            FechaNacimiento = mascota.FechaNacimiento
        };
        await CargarRazasAsync(vm);
        return View(vm);
    }

    [Authorize(Roles = RolesQueEditan)]
    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> Edit(MascotaEditarViewModel vm)
    {
        // El dueño no viene del formulario: se vuelve a leer de la base
        var actual = await _mascotas.ObtenerPorIdAsync(vm.MascotaId);
        if (actual is null) return NotFound();
        vm.ClienteNombre = actual.Cliente;

        if (!ModelState.IsValid)
        {
            await CargarRazasAsync(vm);
            return View(vm);
        }

        try
        {
            await _mascotas.ActualizarAsync(vm.MascotaId, vm.RazaId!.Value, vm.Nombre.Trim(),
                                            vm.Sexo, vm.FechaNacimiento, UsuarioActualId);

            TempData["Exito"] = "Mascota actualizada.";
            return RedirectToAction(nameof(Details), new { id = vm.MascotaId });
        }
        catch (SqlException ex) when (EsErrorDeNegocio(ex))
        {
            ModelState.AddModelError(string.Empty, ex.Message);
            await CargarRazasAsync(vm);
            return View(vm);
        }
    }

    // ---------- Desactivar / reactivar ----------

    [Authorize(Roles = RolesQueEditan)]
    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> CambiarEstado(int id, bool activo)
    {
        try
        {
            // El SP rechaza reactivar una mascota cuyo cliente está inactivo (50001)
            await _mascotas.CambiarEstadoAsync(id, activo, UsuarioActualId);
            TempData["Exito"] = activo ? "Mascota reactivada." : "Mascota desactivada.";
        }
        catch (SqlException ex) when (EsErrorDeNegocio(ex))
        {
            TempData["Error"] = ex.Message;
        }

        return RedirectToAction(nameof(Index));
    }
}
