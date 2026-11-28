// Models/MedicamentoModels.cs
using System.ComponentModel.DataAnnotations;

namespace JEWA.Web.Models;

// Producto del inventario con EsMedicamento = 1
public class Medicamento
{
    public int ProductoId { get; set; }

    [Required(ErrorMessage = "El nombre es obligatorio.")]
    [StringLength(100, MinimumLength = 2, ErrorMessage = "El nombre debe tener entre 2 y 100 caracteres.")]
    public string Nombre { get; set; } = string.Empty;

    // Solo se muestra: el stock cambia con movimientos
    public int Stock { get; set; }

    // Solo se usa al crear
    [Display(Name = "Stock inicial")]
    [Range(0, 100000, ErrorMessage = "El stock inicial debe estar entre 0 y 100000.")]
    public int? StockInicial { get; set; }

    [Display(Name = "Stock mínimo")]
    [Required(ErrorMessage = "El stock mínimo es obligatorio.")]
    [Range(0, 100000, ErrorMessage = "El stock mínimo debe estar entre 0 y 100000.")]
    public int? StockMinimo { get; set; }

    [Required(ErrorMessage = "El precio es obligatorio.")]
    [Range(typeof(decimal), "0", "99999999.99", ParseLimitsInInvariantCulture = true,
           ErrorMessage = "El precio debe estar entre 0 y 99999999.99.")]
    public decimal? Precio { get; set; }

    public bool Activo { get; set; } = true;

    public bool StockBajo => Stock <= (StockMinimo ?? 0);
}

public class MovimientoItem
{
    public DateTime Fecha { get; set; }
    public string Tipo { get; set; } = string.Empty; // E = entrada, S = salida
    public int Cantidad { get; set; }
    public string? Motivo { get; set; }
}

public class MedicamentoDetalleViewModel
{
    public Medicamento Medicamento { get; set; } = new();
    public List<MovimientoItem> Movimientos { get; set; } = new();
}

public class MedicamentoIndexViewModel
{
    public string? Texto { get; set; }
    public bool SoloActivos { get; set; } = true;
    public bool SoloStockBajo { get; set; }
    public List<Medicamento> Medicamentos { get; set; } = new();
}
