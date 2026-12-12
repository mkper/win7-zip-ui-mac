extension BrowserPane {
    struct Crumb: Identifiable {
        let icon: String?
        let title: String
        let location: BrowserLocation
        var id: String { location.editablePath }
    }
}
