using JEWA.Web.Data;
using JEWA.Web.Models;
using Microsoft.AspNetCore.Mvc;

namespace JEWA.Web.ViewComponents;

/// <summary>
/// Bloque "Mascotas" para la ficha del cliente. Se usa con una sola línea en la vista:
/// @await Component.InvokeAsync("MascotasDeCliente", new { clienteId = Model.ClienteId, clienteActivo = Model.Activo })
/// </summary>
public class MascotasDeClienteViewComponent : ViewComponent
{
    private readonly MascotaRepository _mascotas;

    public MascotasDeClienteViewComponent(MascotaRepository mascotas) => _mascotas = mascotas;

    public async Task<IViewComponentResult> InvokeAsync(int clienteId, bool clienteActivo = true)
    {
        var lista = await _mascotas.BuscarAsync(null, soloActivos: true, clienteId: clienteId);

        return View(new MascotasDeClienteViewModel
        {
            ClienteId = clienteId,
            ClienteActivo = clienteActivo,
            Mascotas = lista
        });
    }
}
