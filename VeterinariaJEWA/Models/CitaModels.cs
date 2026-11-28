// Models/CitaModels.cs
using System.ComponentModel.DataAnnotations;

namespace JEWA.Web.Models;

// Fila que devuelven usp_Cita_Buscar y usp_Cita_ObtenerPorId
public class CitaItem
{
    public int CitaId { get; set; }
    public DateTime FechaHora { get; set; }
    public int MascotaId { get; set; }
    public string Mascota { get; set; } = string.Empty;
    public string Cliente { get; set; } = string.Empty;
    public string Telefono { get; set; } = string.Empty;
    public int VeterinarioId { get; set; }
    public string Veterinario { get; set; } = string.Empty;
    public int TipoCitaId { get; set; }
    public string Tipo { get; set; } = string.Empty;
    public string Estado { get; set; } = string.Empty;
    public string? Motivo { get; set; }
    public int? ConsultaId { get; set; }

    // Se puede editar, cancelar o atender
    public bool Pendiente => Estado != "Atendida" && Estado != "Cancelada" && ConsultaId is null;
}

public class TipoCitaOpcion
{
    public int TipoCitaId { get; set; }
    public string Nombre { get; set; } = string.Empty;
}

// Formulario de Crear y Editar
public class CitaFormViewModel
{
    public int CitaId { get; set; }
    public int MascotaId { get; set; }

    [Display(Name = "Veterinario")]
    [Required(ErrorMessage = "El veterinario es obligatorio.")]
    public int? VeterinarioId { get; set; }

    [Display(Name = "Tipo de cita")]
    [Required(ErrorMessage = "El tipo de cita es obligatorio.")]
    public int? TipoCitaId { get; set; }

    [Display(Name = "Fecha y hora")]
    [Required(ErrorMessage = "La fecha y hora son obligatorias.")]
    [DisplayFormat(DataFormatString = "{0:yyyy-MM-ddTHH\\:mm}", ApplyFormatInEditMode = true)]
    public DateTime? FechaHora { get; set; }

    [Display(Name = "Motivo (opcional)")]
    [StringLength(200, ErrorMessage = "El motivo no puede superar los 200 caracteres.")]
    public string? Motivo { get; set; }
}

public class CitaIndexViewModel
{
    public string? Texto { get; set; }
    public DateTime? Desde { get; set; }
    public DateTime? Hasta { get; set; }
    public string? Estado { get; set; }
    public List<CitaItem> Citas { get; set; } = new();
}
