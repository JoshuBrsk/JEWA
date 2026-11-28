// Controllers/ConsultasController.cs
using System.Security.Claims;
using JEWA.Web.Data;
using JEWA.Web.Models;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Rendering;
using Microsoft.Data.SqlClient;

namespace JEWA.Web.Controllers;

// Igual que en el menú: solo Administrador y Veterinario ven el detalle clínico.
// El menú solo oculta el enlace; esta restricción es la protección real.
[Authorize(Roles = "Administrador,Veterinario")]
public class ConsultasController : Controller
{
    // Errores de negocio que lanzan los SPs con THROW
    private const int DatosInvalidos = 50001;
    private const int NoExiste = 50002;
    private const int Duplicado = 50003;

    private readonly ConsultaRepository _consultas;

    public ConsultasController(ConsultaRepository consultas) => _consultas = consultas;

    // Id del usuario logueado (claim NameIdentifier). Va a @UsuarioEjecutorId para la bitácora.
    private int? UsuarioActualId =>
        int.TryParse(User.FindFirstValue(ClaimTypes.NameIdentifier), out var id) ? id : null;

    private static bool EsErrorDeNegocio(SqlException ex) =>
        ex.Number is DatosInvalidos or NoExiste or Duplicado;

    // Ejecuta una acción de los SPs y deja el resultado en TempData (lo muestra _Alertas).
    private async Task EjecutarAsync(Func<Task> accion, string mensajeExito)
    {
        try
        {
            await accion();
            TempData["Exito"] = mensajeExito;
        }
        catch (SqlException ex) when (EsErrorDeNegocio(ex))
        {
            TempData["Error"] = ex.Message;
        }
    }

    // Registra en Personal a los usuarios veterinarios activos que todavía no estén.
    // Si el SP devuelve un error de negocio, se muestra en el formulario.
    private async Task SincronizarVeterinariosAsync()
    {
        try
        {
            await _consultas.SincronizarVeterinariosAsync(UsuarioActualId);
        }
        catch (SqlException ex) when (EsErrorDeNegocio(ex))
        {
            ModelState.AddModelError(string.Empty, ex.Message);
        }
    }

    // Datos que necesita el formulario de Crear (mascota fija + lista de veterinarios)
    private async Task CargarFormularioCrearAsync(MascotaOpcion mascota, int? veterinarioId)
    {
        var veterinarios = await _consultas.ListarVeterinariosAsync();

        ViewBag.Mascota = mascota;
        ViewBag.Veterinarios = new SelectList(
            veterinarios,
            nameof(PersonalOpcion.PersonalId),
            nameof(PersonalOpcion.NombreCompleto),
            veterinarioId);
    }

    // ---------------------------------------------------------------
    // LISTADO / HISTORIAL
    //   GET /Consultas?texto=...&desde=...&hasta=...
    //   GET /Consultas?mascotaId=5   (historial clínico de esa mascota)
    // ---------------------------------------------------------------
    [HttpGet]
    public async Task<IActionResult> Index(string? texto, DateTime? desde, DateTime? hasta, int? mascotaId)
    {
        var vm = new ConsultaIndexViewModel
        {
            Texto = texto,
            Desde = desde,
            Hasta = hasta,
            MascotaId = mascotaId
        };

        if (mascotaId is not null)
        {
            var mascota = await _consultas.ObtenerMascotaAsync(mascotaId.Value);
            if (mascota is null)
                return NotFound();

            vm.MascotaNombre = mascota.Nombre;
            vm.ClienteNombre = mascota.Cliente;
        }

        try
        {
            vm.Consultas = await _consultas.BuscarAsync(texto, desde, hasta, mascotaId);
        }
        catch (SqlException ex) when (EsErrorDeNegocio(ex))
        {
            // Ej.: 50001 "La fecha «desde» no puede ser posterior a la fecha «hasta»."
            ModelState.AddModelError(string.Empty, ex.Message);
        }

        return View(vm);
    }

    // ---------------------------------------------------------------
    // PASO 1 DE UNA CONSULTA NUEVA: elegir la mascota
    // ---------------------------------------------------------------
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

    // ---------------------------------------------------------------
    // DETALLE (aquí se agregan diagnósticos, tratamientos y medicamentos)
    // ---------------------------------------------------------------
    [HttpGet]
    public async Task<IActionResult> Details(int id)
    {
        var consulta = await _consultas.ObtenerPorIdAsync(id);
        if (consulta is null)
            return NotFound();

        consulta.MedicamentosDisponibles = await _consultas.ListarMedicamentosAsync(soloConStock: true);
        return View(consulta);
    }

    // ---------------------------------------------------------------
    // CREAR     GET /Consultas/Create?mascotaId=5[&citaId=3]
    // ---------------------------------------------------------------
    [HttpGet]
    public async Task<IActionResult> Create(int? mascotaId, int? citaId)
    {
        if (mascotaId is null)
            return RedirectToAction(nameof(SeleccionarMascota));

        var mascota = await _consultas.ObtenerMascotaAsync(mascotaId.Value);
        if (mascota is null)
            return NotFound();

        var modelo = new ConsultaCrearViewModel
        {
            MascotaId = mascota.MascotaId,
            CitaId = citaId
        };

        // Va antes de preseleccionar y listar, para incluir a los veterinarios recién creados
        await SincronizarVeterinariosAsync();

        // Si quien inicia sesión es un veterinario vinculado en Personal, se preselecciona
        var personal = UsuarioActualId is int usuarioId
            ? await _consultas.ObtenerPersonalPorUsuarioAsync(usuarioId)
            : null;

        if (personal is { Cargo: "Veterinario" })
            modelo.VeterinarioId = personal.PersonalId;

        await CargarFormularioCrearAsync(mascota, modelo.VeterinarioId);
        return View(modelo);
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> Create(ConsultaCrearViewModel modelo)
    {
        var mascota = await _consultas.ObtenerMascotaAsync(modelo.MascotaId);
        if (mascota is null)
            return NotFound();

        if (ModelState.IsValid)
        {
            try
            {
                var nuevoId = await _consultas.CrearAsync(modelo, UsuarioActualId);

                TempData["Exito"] = "Consulta registrada correctamente.";
                return RedirectToAction(nameof(Details), new { id = nuevoId });
            }
            catch (SqlException ex) when (EsErrorDeNegocio(ex))
            {
                // 50001 datos inválidos (ej. mascota inactiva), 50002 no existe, 50003 cita ya atendida
                ModelState.AddModelError(string.Empty, ex.Message);
            }
        }

        await CargarFormularioCrearAsync(mascota, modelo.VeterinarioId);
        return View(modelo);
    }

    // ---------------------------------------------------------------
    // EDITAR (motivo, observaciones y signos vitales)
    // ---------------------------------------------------------------
    [HttpGet]
    public async Task<IActionResult> Edit(int id)
    {
        var consulta = await _consultas.ObtenerPorIdAsync(id);
        if (consulta is null)
            return NotFound();

        ViewBag.Consulta = consulta;
        return View(new ConsultaEditarViewModel
        {
            ConsultaId = consulta.ConsultaId,
            Motivo = consulta.Motivo,
            Observaciones = consulta.Observaciones,
            PesoKg = consulta.PesoKg,
            TemperaturaC = consulta.TemperaturaC,
            FrecuenciaCardiaca = consulta.FrecuenciaCardiaca,
            FrecuenciaRespiratoria = consulta.FrecuenciaRespiratoria
        });
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> Edit(int id, ConsultaEditarViewModel modelo)
    {
        if (id != modelo.ConsultaId)
            return BadRequest();

        if (ModelState.IsValid)
        {
            try
            {
                await _consultas.ActualizarAsync(modelo, UsuarioActualId);

                TempData["Exito"] = "Consulta actualizada correctamente.";
                return RedirectToAction(nameof(Details), new { id });
            }
            catch (SqlException ex) when (ex.Number == NoExiste)
            {
                TempData["Error"] = ex.Message;
                return RedirectToAction(nameof(Index));
            }
            catch (SqlException ex) when (ex.Number is DatosInvalidos or Duplicado)
            {
                ModelState.AddModelError(string.Empty, ex.Message);
            }
        }

        var consulta = await _consultas.ObtenerPorIdAsync(id);
        if (consulta is null)
            return NotFound();

        ViewBag.Consulta = consulta;
        return View(modelo);
    }

    // ---------------------------------------------------------------
    // DIAGNÓSTICOS (formularios de la pantalla de detalle)
    // ---------------------------------------------------------------
    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> AgregarDiagnostico(int consultaId, string? descripcion)
    {
        await EjecutarAsync(
            () => _consultas.AgregarDiagnosticoAsync(consultaId, descripcion, UsuarioActualId),
            "Diagnóstico agregado.");

        return RedirectToAction(nameof(Details), new { id = consultaId });
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> EliminarDiagnostico(int consultaId, int diagnosticoId)
    {
        await EjecutarAsync(
            () => _consultas.EliminarDiagnosticoAsync(diagnosticoId, UsuarioActualId),
            "Diagnóstico eliminado.");

        return RedirectToAction(nameof(Details), new { id = consultaId });
    }

    // ---------------------------------------------------------------
    // TRATAMIENTOS
    // ---------------------------------------------------------------
    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> AgregarTratamiento(int consultaId, string? descripcion)
    {
        await EjecutarAsync(
            () => _consultas.AgregarTratamientoAsync(consultaId, descripcion, UsuarioActualId),
            "Tratamiento agregado.");

        return RedirectToAction(nameof(Details), new { id = consultaId });
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> EliminarTratamiento(int consultaId, int tratamientoId)
    {
        await EjecutarAsync(
            () => _consultas.EliminarTratamientoAsync(tratamientoId, UsuarioActualId),
            "Tratamiento eliminado.");

        return RedirectToAction(nameof(Details), new { id = consultaId });
    }

    // ---------------------------------------------------------------
    // MEDICAMENTOS DE UN TRATAMIENTO (descuentan y devuelven stock)
    // ---------------------------------------------------------------
    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> AgregarMedicamento(
        int consultaId, int tratamientoId, int? productoId, int? cantidad, string? dosis, string? frecuencia)
    {
        await EjecutarAsync(
            () => _consultas.AgregarMedicamentoAsync(tratamientoId, productoId, cantidad, dosis, frecuencia, UsuarioActualId),
            "Medicamento agregado. El stock del inventario se descontó.");

        return RedirectToAction(nameof(Details), new { id = consultaId });
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> QuitarMedicamento(int consultaId, int tratamientoId, int productoId)
    {
        await EjecutarAsync(
            () => _consultas.QuitarMedicamentoAsync(tratamientoId, productoId, UsuarioActualId),
            "Medicamento quitado. El stock volvió al inventario.");

        return RedirectToAction(nameof(Details), new { id = consultaId });
    }
}