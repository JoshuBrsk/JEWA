// Controllers/CitasController.cs
using System.Security.Claims;
using JEWA.Web.Data;
using JEWA.Web.Models;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Rendering;
using Microsoft.Data.SqlClient;

namespace JEWA.Web.Controllers;

[Authorize(Roles = "Administrador,Veterinario,Recepcionista")]
public class CitasController : Controller
{
    private readonly CitaRepository _citas;
    private readonly ConsultaRepository _consultas; // mascotas y veterinarios

    public CitasController(CitaRepository citas, ConsultaRepository consultas)
    {
        _citas = citas;
        _consultas = consultas;
    }

    private int? UsuarioActualId =>
        int.TryParse(User.FindFirstValue(ClaimTypes.NameIdentifier), out var id) ? id : null;

    // 50001 datos inválidos, 50002 no existe, 50003 duplicado u horario ocupado
    private static bool EsErrorDeNegocio(SqlException ex) => ex.Number is 50001 or 50002 or 50003;

    // GET /Citas?texto=...&desde=...&hasta=...&estado=...
    [HttpGet]
    public async Task<IActionResult> Index(string? texto, DateTime? desde, DateTime? hasta, string? estado)
    {
        // Al entrar sin filtros se muestra la agenda desde hoy
        if (Request.Query.Count == 0)
            desde = DateTime.Today;

        var vm = new CitaIndexViewModel { Texto = texto, Desde = desde, Hasta = hasta, Estado = estado };

        try
        {
            vm.Citas = await _citas.BuscarAsync(texto, desde, hasta, estado);
        }
        catch (SqlException ex) when (EsErrorDeNegocio(ex))
        {
            ModelState.AddModelError(string.Empty, ex.Message);
        }

        return View(vm);
    }

    // Paso 1 de una cita nueva: elegir la mascota
    [HttpGet]
    public async Task<IActionResult> SeleccionarMascota(string? texto)
    {
        var vm = new SeleccionarMascotaViewModel { Texto = texto };

        try
        {
            vm.Mascotas = await _consultas.BuscarMascotasAsync(texto);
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
        var cita = await _citas.ObtenerPorIdAsync(id);
        return cita is null ? NotFound() : View(cita);
    }

    // GET /Citas/Create?mascotaId=5
    [HttpGet]
    public async Task<IActionResult> Create(int? mascotaId)
    {
        if (mascotaId is null)
            return RedirectToAction(nameof(SeleccionarMascota));

        var mascota = await _consultas.ObtenerMascotaAsync(mascotaId.Value);
        if (mascota is null)
            return NotFound();

        var modelo = new CitaFormViewModel
        {
            MascotaId = mascota.MascotaId,
            FechaHora = DateTime.Today.AddDays(1).AddHours(9)
        };

        await CargarFormularioAsync(mascota, modelo);
        return View(modelo);
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> Create(CitaFormViewModel modelo)
    {
        var mascota = await _consultas.ObtenerMascotaAsync(modelo.MascotaId);
        if (mascota is null)
            return NotFound();

        if (ModelState.IsValid)
        {
            try
            {
                var nuevoId = await _citas.CrearAsync(modelo, UsuarioActualId);

                TempData["Exito"] = "Cita registrada correctamente.";
                return RedirectToAction(nameof(Details), new { id = nuevoId });
            }
            catch (SqlException ex) when (EsErrorDeNegocio(ex))
            {
                ModelState.AddModelError(string.Empty, ex.Message);
            }
        }

        await CargarFormularioAsync(mascota, modelo);
        return View(modelo);
    }

    [HttpGet]
    public async Task<IActionResult> Edit(int id)
    {
        var cita = await _citas.ObtenerPorIdAsync(id);
        if (cita is null)
            return NotFound();

        if (!cita.Pendiente)
        {
            TempData["Error"] = "No se puede editar una cita atendida o cancelada.";
            return RedirectToAction(nameof(Details), new { id });
        }

        var mascota = await _consultas.ObtenerMascotaAsync(cita.MascotaId);
        if (mascota is null)
            return NotFound();

        var modelo = new CitaFormViewModel
        {
            CitaId = cita.CitaId,
            MascotaId = cita.MascotaId,
            VeterinarioId = cita.VeterinarioId,
            TipoCitaId = cita.TipoCitaId,
            FechaHora = cita.FechaHora,
            Motivo = cita.Motivo
        };

        await CargarFormularioAsync(mascota, modelo);
        return View(modelo);
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> Edit(int id, CitaFormViewModel modelo)
    {
        if (id != modelo.CitaId)
            return BadRequest();

        var cita = await _citas.ObtenerPorIdAsync(id);
        if (cita is null)
            return NotFound();

        if (ModelState.IsValid)
        {
            try
            {
                await _citas.ActualizarAsync(modelo, UsuarioActualId);

                TempData["Exito"] = "Cita actualizada correctamente.";
                return RedirectToAction(nameof(Details), new { id });
            }
            catch (SqlException ex) when (EsErrorDeNegocio(ex))
            {
                ModelState.AddModelError(string.Empty, ex.Message);
            }
        }

        var mascota = await _consultas.ObtenerMascotaAsync(cita.MascotaId);
        if (mascota is null)
            return NotFound();

        await CargarFormularioAsync(mascota, modelo);
        return View(modelo);
    }

    // cancelar = true cancela; false reactiva
    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> CambiarEstado(int id, bool cancelar)
    {
        try
        {
            await _citas.CambiarEstadoAsync(id, cancelar, UsuarioActualId);
            TempData["Exito"] = cancelar ? "Cita cancelada." : "Cita reactivada.";
        }
        catch (SqlException ex) when (EsErrorDeNegocio(ex))
        {
            TempData["Error"] = ex.Message;
        }

        return RedirectToAction(nameof(Details), new { id });
    }

    // Datos que necesitan los formularios (mascota fija y desplegables)
    private async Task CargarFormularioAsync(MascotaOpcion mascota, CitaFormViewModel modelo)
    {
        try
        {
            await _consultas.SincronizarVeterinariosAsync(UsuarioActualId);
        }
        catch (SqlException ex) when (EsErrorDeNegocio(ex))
        {
            ModelState.AddModelError(string.Empty, ex.Message);
        }

        var veterinarios = await _consultas.ListarVeterinariosAsync();
        var tipos = await _citas.ListarTiposAsync();

        ViewBag.Mascota = mascota;
        ViewBag.Veterinarios = new SelectList(
            veterinarios,
            nameof(PersonalOpcion.PersonalId),
            nameof(PersonalOpcion.NombreCompleto),
            modelo.VeterinarioId);
        ViewBag.Tipos = new SelectList(
            tipos,
            nameof(TipoCitaOpcion.TipoCitaId),
            nameof(TipoCitaOpcion.Nombre),
            modelo.TipoCitaId);
    }
}
