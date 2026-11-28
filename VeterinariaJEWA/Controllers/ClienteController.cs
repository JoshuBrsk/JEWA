// Controllers/ClientesController.cs
using System.Security.Claims;
using JEWA.Web.Data;
using JEWA.Web.Models;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Data.SqlClient;

namespace JEWA.Web.Controllers;

// Sin [Authorize]: el FallbackPolicy de Program.cs ya exige sesión en todo el sitio.
public class ClientesController : Controller
{
    // Errores de negocio que lanzan los SPs con THROW
    private const int DatosInvalidos = 50001;
    private const int NoExiste = 50002;
    private const int Duplicado = 50003;

    private readonly ClienteRepository _clientes;

    public ClientesController(ClienteRepository clientes) => _clientes = clientes;

    // Id del usuario logueado (claim NameIdentifier). Va a @UsuarioEjecutorId para la bitácora.
    private int? UsuarioActualId =>
        int.TryParse(User.FindFirstValue(ClaimTypes.NameIdentifier), out var id) ? id : null;

    private static bool EsErrorDeNegocio(SqlException ex) =>
        ex.Number is DatosInvalidos or NoExiste or Duplicado;

    // ---------------------------------------------------------------
    // LISTADO / BÚSQUEDA     GET /Clientes?texto=...&soloActivos=true
    // ---------------------------------------------------------------
    [HttpGet]
    public async Task<IActionResult> Index(string? texto, bool soloActivos = true)
    {
        var vm = new ClienteIndexViewModel { Texto = texto, SoloActivos = soloActivos };

        try
        {
            vm.Clientes = await _clientes.BuscarAsync(texto, soloActivos);
        }
        catch (SqlException ex) when (EsErrorDeNegocio(ex))
        {
            // Ej.: texto de búsqueda de más de 100 caracteres (50001)
            ModelState.AddModelError(string.Empty, ex.Message);
        }

        return View(vm);
    }

    // ---------------------------------------------------------------
    // DETALLE     GET /Clientes/Details/5
    // ---------------------------------------------------------------
    [HttpGet]
    public async Task<IActionResult> Details(int id)
    {
        var cliente = await _clientes.ObtenerPorIdAsync(id);
        return cliente is null ? NotFound() : View(cliente);
    }

    // ---------------------------------------------------------------
    // CREAR
    // ---------------------------------------------------------------
    [HttpGet]
    public IActionResult Create() => View(new Cliente());

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> Create(
        [Bind("Nombre,Apellido,Telefono,Correo,Direccion")] Cliente modelo)
    {
        if (!ModelState.IsValid)
            return View(modelo);

        try
        {
            var nuevoId = await _clientes.CrearAsync(modelo, UsuarioActualId);

            TempData["Exito"] = "Cliente registrado correctamente.";
            return RedirectToAction(nameof(Details), new { id = nuevoId });
        }
        catch (SqlException ex) when (EsErrorDeNegocio(ex))
        {
            // 50001 datos inválidos / 50003 duplicado: se muestra el mensaje del SP en el formulario
            ModelState.AddModelError(string.Empty, ex.Message);
            return View(modelo);
        }
    }

    // ---------------------------------------------------------------
    // EDITAR
    // ---------------------------------------------------------------
    [HttpGet]
    public async Task<IActionResult> Edit(int id)
    {
        var cliente = await _clientes.ObtenerPorIdAsync(id);
        return cliente is null ? NotFound() : View(cliente);
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> Edit(
        int id,
        [Bind("ClienteId,Nombre,Apellido,Telefono,Correo,Direccion")] Cliente modelo)
    {
        if (id != modelo.ClienteId)
            return BadRequest();

        if (!ModelState.IsValid)
            return View(modelo);

        try
        {
            await _clientes.ActualizarAsync(modelo, UsuarioActualId);

            TempData["Exito"] = "Cliente actualizado correctamente.";
            return RedirectToAction(nameof(Details), new { id });
        }
        catch (SqlException ex) when (ex.Number == NoExiste)
        {
            // El cliente ya no existe: no tiene sentido volver al formulario
            TempData["Error"] = ex.Message;
            return RedirectToAction(nameof(Index));
        }
        catch (SqlException ex) when (ex.Number is DatosInvalidos or Duplicado)
        {
            ModelState.AddModelError(string.Empty, ex.Message);
            return View(modelo);
        }
    }

    // ---------------------------------------------------------------
    // BAJA LÓGICA / REACTIVACIÓN     POST /Clientes/CambiarEstado
    // (no hay Delete físico: la baja es solo Activo = 0)
    // ---------------------------------------------------------------
    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> CambiarEstado(int id, bool activo)
    {
        try
        {
            await _clientes.CambiarEstadoAsync(id, activo, UsuarioActualId);

            TempData["Exito"] = activo
                ? "Cliente reactivado correctamente."
                : "Cliente desactivado correctamente.";
        }
        catch (SqlException ex) when (EsErrorDeNegocio(ex))
        {
            TempData["Error"] = ex.Message;
        }

        return RedirectToAction(nameof(Index));
    }
}