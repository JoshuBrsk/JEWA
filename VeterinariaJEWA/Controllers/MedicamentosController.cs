// Controllers/MedicamentosController.cs
using System.Security.Claims;
using JEWA.Web.Data;
using JEWA.Web.Models;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Data.SqlClient;

namespace JEWA.Web.Controllers;

[Authorize(Roles = "Administrador,Veterinario")]
public class MedicamentosController : Controller
{
    private readonly MedicamentoRepository _medicamentos;

    public MedicamentosController(MedicamentoRepository medicamentos) => _medicamentos = medicamentos;

    private int? UsuarioActualId =>
        int.TryParse(User.FindFirstValue(ClaimTypes.NameIdentifier), out var id) ? id : null;

    // 50001 datos inválidos, 50002 no existe, 50003 duplicado
    private static bool EsErrorDeNegocio(SqlException ex) => ex.Number is 50001 or 50002 or 50003;

    [HttpGet]
    public async Task<IActionResult> Index(string? texto, bool soloActivos = true, bool soloStockBajo = false)
    {
        var vm = new MedicamentoIndexViewModel
        {
            Texto = texto,
            SoloActivos = soloActivos,
            SoloStockBajo = soloStockBajo
        };

        try
        {
            vm.Medicamentos = await _medicamentos.BuscarAsync(texto, soloActivos, soloStockBajo);
        }
        catch (SqlException ex) when (EsErrorDeNegocio(ex))
        {
            ModelState.AddModelError(string.Empty, ex.Message);
        }

        return View(vm);
    }

    [HttpGet]
    public async Task<IActionResult> Details(int id)
    {
        var detalle = await _medicamentos.ObtenerPorIdAsync(id);
        return detalle is null ? NotFound() : View(detalle);
    }

    [HttpGet]
    public IActionResult Create() =>
        View(new Medicamento { StockInicial = 0, StockMinimo = 0 });

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> Create(Medicamento modelo)
    {
        if (ModelState.IsValid)
        {
            try
            {
                var nuevoId = await _medicamentos.CrearAsync(modelo, UsuarioActualId);

                TempData["Exito"] = "Medicamento registrado correctamente.";
                return RedirectToAction(nameof(Details), new { id = nuevoId });
            }
            catch (SqlException ex) when (EsErrorDeNegocio(ex))
            {
                ModelState.AddModelError(string.Empty, ex.Message);
            }
        }

        return View(modelo);
    }

    [HttpGet]
    public async Task<IActionResult> Edit(int id)
    {
        var detalle = await _medicamentos.ObtenerPorIdAsync(id);
        return detalle is null ? NotFound() : View(detalle.Medicamento);
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> Edit(int id, Medicamento modelo)
    {
        if (id != modelo.ProductoId)
            return BadRequest();

        if (ModelState.IsValid)
        {
            try
            {
                await _medicamentos.ActualizarAsync(modelo, UsuarioActualId);

                TempData["Exito"] = "Medicamento actualizado correctamente.";
                return RedirectToAction(nameof(Details), new { id });
            }
            catch (SqlException ex) when (EsErrorDeNegocio(ex))
            {
                ModelState.AddModelError(string.Empty, ex.Message);
            }
        }

        return View(modelo);
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> CambiarEstado(int id, bool activo)
    {
        try
        {
            await _medicamentos.CambiarEstadoAsync(id, activo, UsuarioActualId);
            TempData["Exito"] = activo ? "Medicamento reactivado." : "Medicamento desactivado.";
        }
        catch (SqlException ex) when (EsErrorDeNegocio(ex))
        {
            TempData["Error"] = ex.Message;
        }

        return RedirectToAction(nameof(Index));
    }

    // Entrada o salida manual desde la pantalla de detalle
    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> AjustarStock(int id, string? tipo, int? cantidad, string? motivo)
    {
        try
        {
            await _medicamentos.AjustarStockAsync(id, tipo, cantidad, motivo, UsuarioActualId);
            TempData["Exito"] = "Stock actualizado.";
        }
        catch (SqlException ex) when (EsErrorDeNegocio(ex))
        {
            TempData["Error"] = ex.Message;
        }

        return RedirectToAction(nameof(Details), new { id });
    }
}
