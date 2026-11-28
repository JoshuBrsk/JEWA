// Models/ConsultaViewModels.cs
using System.ComponentModel.DataAnnotations;

namespace JEWA.Web.Models;

// ---------- Filas que devuelven los SPs de consultas ----------

// usp_Consulta_Buscar
public class ConsultaResumen
{
    public int ConsultaId { get; set; }
    public DateTime Fecha { get; set; }
    public int? CitaId { get; set; }
    public int MascotaId { get; set; }
    public string Mascota { get; set; } = "";
    public int ClienteId { get; set; }
    public string Cliente { get; set; } = "";
    public int VeterinarioId { get; set; }
    public string Veterinario { get; set; } = "";
    public string Motivo { get; set; } = "";
    public string? Diagnostico { get; set; }
}

public class DiagnosticoItem
{
    public int DiagnosticoId { get; set; }
    public string Descripcion { get; set; } = "";
}

public class TratamientoItem
{
    public int TratamientoId { get; set; }
    public string Descripcion { get; set; } = "";
}

public class MedicamentoTratamientoItem
{
    public int TratamientoId { get; set; }
    public int ProductoId { get; set; }
    public string Producto { get; set; } = "";
    public int Cantidad { get; set; }
    public string Dosis { get; set; } = "";
    public string? Frecuencia { get; set; }
}

// usp_Consulta_ObtenerPorId (4 conjuntos de resultados)
public class ConsultaDetalle
{
    public int ConsultaId { get; set; }
    public int? CitaId { get; set; }
    public int MascotaId { get; set; }
    public string Mascota { get; set; } = "";
    public int ClienteId { get; set; }
    public string Cliente { get; set; } = "";
    public string Especie { get; set; } = "";
    public string Raza { get; set; } = "";
    public int VeterinarioId { get; set; }
    public string Veterinario { get; set; } = "";
    public DateTime Fecha { get; set; }
    public string Motivo { get; set; } = "";
    public string? Observaciones { get; set; }

    public decimal? PesoKg { get; set; }
    public decimal? TemperaturaC { get; set; }
    public int? FrecuenciaCardiaca { get; set; }
    public int? FrecuenciaRespiratoria { get; set; }

    public List<DiagnosticoItem> Diagnosticos { get; set; } = new();
    public List<TratamientoItem> Tratamientos { get; set; } = new();
    public List<MedicamentoTratamientoItem> Medicamentos { get; set; } = new();

    // Lo llena el controller para el desplegable de "agregar medicamento"
    public List<MedicamentoOpcion> MedicamentosDisponibles { get; set; } = new();

    public IEnumerable<MedicamentoTratamientoItem> MedicamentosDe(int tratamientoId) =>
        Medicamentos.Where(m => m.TratamientoId == tratamientoId);
}

// ---------- Opciones para desplegables y buscador ----------

// usp_Mascota_Buscar / usp_Mascota_ObtenerPorId
public class MascotaOpcion
{
    public int MascotaId { get; set; }
    public int ClienteId { get; set; }
    public string Cliente { get; set; } = "";
    public string Nombre { get; set; } = "";
    public string Especie { get; set; } = "";
    public string Raza { get; set; } = "";
    public string Sexo { get; set; } = "";
    public DateTime? FechaNacimiento { get; set; }
    public bool Activo { get; set; }

    public string SexoTexto => Sexo == "M" ? "Macho" : "Hembra";
}

// usp_Personal_Listar / usp_Personal_ObtenerPorUsuario
public class PersonalOpcion
{
    public int PersonalId { get; set; }
    public int? UsuarioId { get; set; }
    public string Nombre { get; set; } = "";
    public string Apellido { get; set; } = "";
    public string Cargo { get; set; } = "";

    public string NombreCompleto => $"{Nombre} {Apellido}";
}

// inventario.usp_Medicamento_Listar
public class MedicamentoOpcion
{
    public int ProductoId { get; set; }
    public string Nombre { get; set; } = "";
    public int Stock { get; set; }
}

// ---------- Pantallas ----------

public class ConsultaIndexViewModel
{
    public string? Texto { get; set; }
    public DateTime? Desde { get; set; }
    public DateTime? Hasta { get; set; }

    // Si viene, la pantalla es el historial clínico de esa mascota
    public int? MascotaId { get; set; }
    public string? MascotaNombre { get; set; }
    public string? ClienteNombre { get; set; }

    public List<ConsultaResumen> Consultas { get; set; } = new();
}

public class SeleccionarMascotaViewModel
{
    public string? Texto { get; set; }
    public List<MascotaOpcion> Mascotas { get; set; } = new();
}

// Campos comunes de Crear y Editar. Aquí solo van validaciones básicas para dar
// feedback rápido; el SP valida todo de nuevo y su mensaje sale en el resumen de errores.
public class ConsultaDatosViewModel
{
    [Required(ErrorMessage = "Escribe el motivo de la consulta.")]
    [StringLength(200, MinimumLength = 3, ErrorMessage = "El motivo debe tener entre 3 y 200 caracteres.")]
    public string Motivo { get; set; } = "";

    [StringLength(500, ErrorMessage = "Las observaciones no pueden pasar de 500 caracteres.")]
    public string? Observaciones { get; set; }

    [Display(Name = "Peso (kg)")]
    [Range(0.01, 500, ErrorMessage = "El peso debe estar entre 0.01 y 500 kg.")]
    public decimal? PesoKg { get; set; }

    [Display(Name = "Temperatura (°C)")]
    [Range(30, 45, ErrorMessage = "La temperatura debe estar entre 30 y 45 °C.")]
    public decimal? TemperaturaC { get; set; }

    [Display(Name = "Frecuencia cardíaca (lpm)")]
    [Range(20, 400, ErrorMessage = "La frecuencia cardíaca debe estar entre 20 y 400 lpm.")]
    public int? FrecuenciaCardiaca { get; set; }

    [Display(Name = "Frecuencia respiratoria (rpm)")]
    [Range(5, 200, ErrorMessage = "La frecuencia respiratoria debe estar entre 5 y 200 rpm.")]
    public int? FrecuenciaRespiratoria { get; set; }
}

public class ConsultaCrearViewModel : ConsultaDatosViewModel
{
    public int MascotaId { get; set; }

    // Opcional: viene del módulo de Citas cuando la consulta atiende una cita
    public int? CitaId { get; set; }

    [Required(ErrorMessage = "Elige el veterinario que atiende.")]
    [Display(Name = "Veterinario")]
    public int? VeterinarioId { get; set; }

    [Display(Name = "Diagnóstico (opcional)")]
    [StringLength(500, MinimumLength = 3, ErrorMessage = "El diagnóstico debe tener entre 3 y 500 caracteres.")]
    public string? Diagnostico { get; set; }

    [Display(Name = "Tratamiento (opcional)")]
    [StringLength(500, MinimumLength = 3, ErrorMessage = "El tratamiento debe tener entre 3 y 500 caracteres.")]
    public string? Tratamiento { get; set; }
}

public class ConsultaEditarViewModel : ConsultaDatosViewModel
{
    public int ConsultaId { get; set; }
}
