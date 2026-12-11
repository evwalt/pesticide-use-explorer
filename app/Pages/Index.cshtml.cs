using System.Data;
using System.Globalization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;
using Npgsql;
using NpgsqlTypes;

namespace Explorer.Pages;

public sealed class IndexModel(NpgsqlDataSource source) : PageModel
{
    public const int ReleaseYear = 2024;

    public record Choice(int Code, string Name);
    public record CountyTotal(string Name, long Reports, decimal? ProductPounds, decimal? IngredientPounds);
    public record Ingredient(string County, string Name, decimal Pounds);
    public List<Choice> Counties { get; } = [];
    public List<Choice> Sites { get; } = [];
    public List<CountyTotal> Totals { get; } = [];
    public List<Ingredient> Ingredients { get; } = [];
    public string MapJson { get; private set; } = "{}";
    public long Reports => Totals.Sum(row => row.Reports);
    public decimal? IngredientPounds => Totals.Exists(row => row.IngredientPounds.HasValue)
        ? Totals.Sum(row => row.IngredientPounds) : null;
    public string MonthName => Month is int month ? CultureInfo.InvariantCulture.DateTimeFormat.GetMonthName(month) : "Full year";

    [BindProperty(SupportsGet = true)] public int? County { get; set; }
    [BindProperty(SupportsGet = true)] public int? Month { get; set; }
    [BindProperty(SupportsGet = true)] public int? Site { get; set; }

    public async Task<IActionResult> OnGetAsync(CancellationToken cancellationToken)
    {
        if (!ModelState.IsValid || Month is < 1 or > 12)
            return BadRequest("Choose a month from 1 to 12 and valid county and site codes.");

        await using var connection = await source.OpenConnectionAsync(cancellationToken);
        await using var transaction = await connection.BeginTransactionAsync(IsolationLevel.RepeatableRead, cancellationToken);
        await using (var choices = new NpgsqlBatch(connection, transaction))
        {
            choices.BatchCommands.Add(new NpgsqlBatchCommand("""
                SELECT county_code::integer, county FROM reporting.coverage
                WHERE report_year = 2024 ORDER BY county
                """));
            choices.BatchCommands.Add(new NpgsqlBatchCommand("""
                SELECT DISTINCT site_code, site FROM reporting.application
                WHERE report_year = 2024 ORDER BY site, site_code
                """));
            await using var reader = await choices.ExecuteReaderAsync(cancellationToken);
            while (await reader.ReadAsync(cancellationToken))
                Counties.Add(new Choice(reader.GetInt32(0), reader.GetString(1)));
            await reader.NextResultAsync(cancellationToken);
            while (await reader.ReadAsync(cancellationToken))
                Sites.Add(new Choice(reader.GetInt32(0), reader.GetString(1)));
        }

        if ((County.HasValue && !Counties.Exists(choice => choice.Code == County))
            || (Site.HasValue && !Sites.Exists(choice => choice.Code == Site)))
            return BadRequest("Choose a county and site from this release.");

        await using (var query = new NpgsqlBatch(connection, transaction))
        {
            query.BatchCommands.Add(FilterCommand("""
                SELECT county, reports, product_lb, ingredient_lb
                FROM reporting.county_summary($1, $2, $3, $4)
                """));
            query.BatchCommands.Add(FilterCommand("""
                SELECT jsonb_build_object(
                    'type', 'FeatureCollection',
                    'features', jsonb_agg(jsonb_build_object(
                        'type', 'Feature', 'geometry', ST_AsGeoJSON(g.geom)::jsonb,
                        'properties', jsonb_build_object('county', g.county, 'pounds', s.ingredient_lb)
                    ) ORDER BY g.county_code)
                )::text
                FROM reporting.county_geometry g
                LEFT JOIN reporting.county_summary($1, $2, $3, $4) s USING (county_code)
                """));
            query.BatchCommands.Add(FilterCommand("""
                SELECT g.county, i.ingredient, i.pounds
                FROM reporting.top_ingredients($1, $2, 5, $3, $4) i
                JOIN reporting.county_geometry g USING (county_code)
                ORDER BY g.county, i.place
                """));
            await using var reader = await query.ExecuteReaderAsync(cancellationToken);
            while (await reader.ReadAsync(cancellationToken))
                Totals.Add(new CountyTotal(reader.GetString(0), reader.GetInt64(1),
                    NumberOrNull(reader, 2), NumberOrNull(reader, 3)));
            await reader.NextResultAsync(cancellationToken);
            if (await reader.ReadAsync(cancellationToken))
                MapJson = reader.GetString(0).Replace("<", "\\u003c", StringComparison.Ordinal);
            await reader.NextResultAsync(cancellationToken);
            while (await reader.ReadAsync(cancellationToken))
                Ingredients.Add(new Ingredient(reader.GetString(0), reader.GetString(1), reader.GetDecimal(2)));
        }
        await transaction.CommitAsync(cancellationToken);
        return Page();
    }

    private NpgsqlBatchCommand FilterCommand(string sql)
    {
        var command = new NpgsqlBatchCommand(sql);
        command.Parameters.Add(new NpgsqlParameter { NpgsqlDbType = NpgsqlDbType.Integer, Value = ReleaseYear });
        foreach (var value in new[] { County, Month, Site })
            command.Parameters.Add(new NpgsqlParameter { NpgsqlDbType = NpgsqlDbType.Integer, Value = (object?)value ?? DBNull.Value });
        return command;
    }

    private static decimal? NumberOrNull(NpgsqlDataReader reader, int index)
        => reader.IsDBNull(index) ? null : reader.GetDecimal(index);
}
