const container = document.querySelector('#county-map');
const data = document.querySelector('#map-data');

try {
    const map = L.map(container, {
        zoomControl: false,
        attributionControl: false,
        keyboard: false,
        dragging: false,
        scrollWheelZoom: false,
        doubleClickZoom: false,
        boxZoom: false,
        touchZoom: false,
        zoomSnap: 0
    });

    const colors = getComputedStyle(document.documentElement);
    const labelDirections = { Sacramento: 'right', Sonoma: 'top', 'San Francisco': 'bottom' };
    const shapes = L.geoJSON(JSON.parse(data.textContent), {
        interactive: false,
        onEachFeature({ properties: { county, pounds } }, layer) {
            if (pounds !== null) {
                const label = document.createElement('span');
                label.textContent = county;
                layer.bindTooltip(label, { permanent: true, direction: labelDirections[county] ?? 'center' });
            }
        },
        style({ properties: { pounds } }) {
            let band = 'none';
            if (pounds !== null) {
                band = pounds < 10000 ? 'low' : pounds < 100000 ? 'medium' : 'high';
            }
            return {
                color: '#596e66',
                weight: 1,
                fillColor: colors.getPropertyValue('--map-' + band).trim(),
                fillOpacity: 1
            };
        }
    }).addTo(map);

    const fit = () => map.fitBounds(shapes.getBounds(), { padding: [16, 16], animate: false });
    fit();
    map.on('resize', fit);
} catch (error) {
    container.hidden = true;
    document.querySelector('#map-status').textContent = 'The map is unavailable. County results are available in the table.';
    console.error(error);
}
