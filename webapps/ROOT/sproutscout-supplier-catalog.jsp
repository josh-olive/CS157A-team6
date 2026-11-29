<%@ page language="java" contentType="text/html; charset=UTF-8" pageEncoding="UTF-8"%>
<%@ page import="java.sql.*" %>
<%!
    private String escapeHtml(String value) {
        if (value == null) return "";
        return value.replace("&", "&amp;").replace("<", "&lt;")
                    .replace(">", "&gt;").replace("\"", "&quot;")
                    .replace("'", "&#39;");
    }

    private void ensureSupplierFeatureTables(Connection con) throws SQLException {
        try (Statement stmt = con.createStatement()) {
            stmt.executeUpdate("CREATE TABLE IF NOT EXISTS sproutscout.supplier_catalog (" +
                "SupplierEmail VARCHAR(255) NOT NULL, ProductID INT NOT NULL, SupplierDescription VARCHAR(1000), " +
                "Price DECIMAL(10,2) NOT NULL DEFAULT 0.00, MinimumOrderQuantity INT NOT NULL DEFAULT 1, " +
                "Quantity INT NOT NULL DEFAULT 0, RestockThreshold INT NOT NULL DEFAULT 0, " +
                "Status VARCHAR(30) NOT NULL DEFAULT 'Available', PRIMARY KEY (SupplierEmail, ProductID))");
            stmt.executeUpdate("CREATE TABLE IF NOT EXISTS sproutscout.supplier_partners (" +
                "VendorEmail VARCHAR(255) NOT NULL, SupplierEmail VARCHAR(255) NOT NULL, " +
                "Status VARCHAR(30) NOT NULL DEFAULT 'Pending', AutoResupply BOOLEAN NOT NULL DEFAULT FALSE, " +
                "ResupplyThreshold INT NOT NULL DEFAULT 0, Frequency VARCHAR(30) NOT NULL DEFAULT 'Monthly', " +
                "RequestedAt DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, PRIMARY KEY (VendorEmail, SupplierEmail))");
            stmt.executeUpdate("CREATE TABLE IF NOT EXISTS sproutscout.request_schedule (" +
                "RequestID INT NOT NULL PRIMARY KEY, Frequency VARCHAR(30) NOT NULL DEFAULT 'One-time', " +
                "AutoResupply BOOLEAN NOT NULL DEFAULT FALSE, ResupplyThreshold INT NOT NULL DEFAULT 0, " +
                "PartnerRequest BOOLEAN NOT NULL DEFAULT FALSE)");
        }
    }
%>
<!DOCTYPE html>
<html>
<head>
    <meta charset="UTF-8">
    <title>SproutScout - Supplier Catalog</title>
    <link rel="stylesheet" href="styles.css">
    <style>
        .catalog-container { max-width: 1150px; margin: 24px auto; padding: 0 20px; }
        .catalog-card { background: #fff; border: 1px solid #dce5de; border-radius: 10px; padding: 20px; margin-bottom: 24px; }
        .catalog-form { display: grid; grid-template-columns: repeat(auto-fit, minmax(180px, 1fr)); gap: 12px; align-items: end; }
        .catalog-form label { display: flex; flex-direction: column; gap: 5px; color: #1a4329; font-weight: 600; font-size: .9rem; }
        .catalog-form input, .catalog-form textarea, .catalog-form select { padding: 8px 10px; border: 1px solid #cbd5ce; border-radius: 6px; font: inherit; font-weight: normal; }
        .catalog-form textarea { min-height: 70px; resize: vertical; }
        .catalog-wide { grid-column: 1 / -1; }
        .catalog-table { width: 100%; border-collapse: collapse; background: #fff; }
        .catalog-table th, .catalog-table td { padding: 9px; border-bottom: 1px solid #e6ece7; text-align: left; vertical-align: top; }
        .catalog-table th { background: #f2f6f3; color: #1a4329; }
        .catalog-table input, .catalog-table select { width: 100%; box-sizing: border-box; padding: 6px; border: 1px solid #cbd5ce; border-radius: 5px; }
        .catalog-actions { display: flex; gap: 6px; }
        .catalog-actions button { border: 0; border-radius: 5px; padding: 7px 9px; cursor: pointer; }
        .catalog-actions .save { background: #2e6f40; color: #fff; }
        .catalog-actions .delete { background: #fadbd8; color: #8a1c13; }
    </style>
</head>
<body>
    <%@ include file="sproutscout-navbar.jsp" %>
    <div class="catalog-container">
        <%
            String supplierEmail = (String) session.getAttribute("userEmail");
            String role = (String) session.getAttribute("userType");
            if (supplierEmail == null || !"Supplier".equals(role)) {
                response.sendRedirect("sproutscout-home.jsp?error=unauthorized");
                return;
            }

            String dbUrl = "jdbc:mysql://localhost:3306/sproutscout?autoReconnect=true&useSSL=false";
            String dbUser = "root";
            String dbPass = System.getenv("DB_PASSWORD");
            String message = null;
            String error = null;

            Class.forName("com.mysql.cj.jdbc.Driver");
            try (Connection con = DriverManager.getConnection(dbUrl, dbUser, dbPass)) {
                ensureSupplierFeatureTables(con);
                String action = request.getParameter("action");

                if ("saveCatalog".equals(action) && "POST".equalsIgnoreCase(request.getMethod())) {
                    String productName = request.getParameter("productName");
                    String description = request.getParameter("description");
                    double price = Double.parseDouble(request.getParameter("price"));
                    int minimumOrderQuantity = Integer.parseInt(request.getParameter("minimumOrderQuantity"));
                    int quantity = Integer.parseInt(request.getParameter("quantity"));
                    int restockThreshold = Integer.parseInt(request.getParameter("restockThreshold"));
                    String status = request.getParameter("status");

                    if (productName == null || productName.trim().isEmpty() || price < 0 ||
                        minimumOrderQuantity < 1 || quantity < 0 || restockThreshold < 0) {
                        error = "Enter valid product, price, quantity, and threshold values.";
                    } else {
                        int productId = 0;
                        String findProductSql = "SELECT ProductID FROM sproutscout.product WHERE Name = ?";
                        try (PreparedStatement findProduct = con.prepareStatement(findProductSql)) {
                            findProduct.setString(1, productName.trim());
                            try (ResultSet productRs = findProduct.executeQuery()) {
                                if (productRs.next()) productId = productRs.getInt("ProductID");
                            }
                        }

                        if (productId == 0) {
                            String maxIdSql = "SELECT MAX(ProductID) FROM sproutscout.product";
                            int maxProductId = 0;
                            try (PreparedStatement maxStmt = con.prepareStatement(maxIdSql);
                                 ResultSet maxRs = maxStmt.executeQuery()) {
                                if (maxRs.next() && !maxRs.wasNull()) maxProductId = maxRs.getInt(1);
                            }
                            productId = maxProductId + 1;
                            String productSql = "INSERT INTO sproutscout.product (ProductID, Name, Description) VALUES (?, ?, ?)";
                            try (PreparedStatement productStmt = con.prepareStatement(productSql)) {
                                productStmt.setInt(1, productId);
                                productStmt.setString(2, productName.trim());
                                productStmt.setString(3, description);
                                productStmt.executeUpdate();
                            }
                        } else {
                            String updateProductSql = "UPDATE sproutscout.product SET Description = ? WHERE ProductID = ?";
                            try (PreparedStatement updateProduct = con.prepareStatement(updateProductSql)) {
                                updateProduct.setString(1, description);
                                updateProduct.setInt(2, productId);
                                updateProduct.executeUpdate();
                            }
                        }

                        String catalogSql = "INSERT INTO sproutscout.supplier_catalog " +
                            "(SupplierEmail, ProductID, SupplierDescription, Price, MinimumOrderQuantity, Quantity, RestockThreshold, Status) " +
                            "VALUES (?, ?, ?, ?, ?, ?, ?, ?) " +
                            "ON DUPLICATE KEY UPDATE SupplierDescription = VALUES(SupplierDescription), Price = VALUES(Price), " +
                            "MinimumOrderQuantity = VALUES(MinimumOrderQuantity), Quantity = VALUES(Quantity), " +
                            "RestockThreshold = VALUES(RestockThreshold), Status = VALUES(Status)";
                        try (PreparedStatement catalogStmt = con.prepareStatement(catalogSql)) {
                            catalogStmt.setString(1, supplierEmail);
                            catalogStmt.setInt(2, productId);
                            catalogStmt.setString(3, description);
                            catalogStmt.setDouble(4, price);
                            catalogStmt.setInt(5, minimumOrderQuantity);
                            catalogStmt.setInt(6, quantity);
                            catalogStmt.setInt(7, restockThreshold);
                            catalogStmt.setString(8, status);
                            catalogStmt.executeUpdate();
                        }
                        message = "Catalog and inventory updated.";
                    }
                } else if ("deleteCatalog".equals(action) && "POST".equalsIgnoreCase(request.getMethod())) {
                    int productId = Integer.parseInt(request.getParameter("productId"));
                    String deleteSql = "DELETE FROM sproutscout.supplier_catalog WHERE SupplierEmail = ? AND ProductID = ?";
                    try (PreparedStatement deleteStmt = con.prepareStatement(deleteSql)) {
                        deleteStmt.setString(1, supplierEmail);
                        deleteStmt.setInt(2, productId);
                        deleteStmt.executeUpdate();
                    }
                    message = "Product removed from your wholesale catalog.";
                }
        %>
        <h1 class="title">Wholesale Catalog Management</h1>
        <p class="subtitle">Manage products, prices, minimum orders, inventory, and restock status for vendors.</p>

        <% if (message != null) { %><div class="banner-msg"><%= escapeHtml(message) %></div><% } %>
        <% if (error != null) { %><div class="banner-err"><%= escapeHtml(error) %></div><% } %>

        <div class="catalog-card">
            <h2>Add or Update Wholesale Product</h2>
            <form class="catalog-form" action="sproutscout-supplier-catalog.jsp" method="post">
                <input type="hidden" name="action" value="saveCatalog">
                <label>Product name<input name="productName" required></label>
                <label>Wholesale price<input type="number" name="price" min="0" step="0.01" required></label>
                <label>Minimum order quantity<input type="number" name="minimumOrderQuantity" min="1" value="1" required></label>
                <label>Current quantity<input type="number" name="quantity" min="0" value="0" required></label>
                <label>Restock threshold<input type="number" name="restockThreshold" min="0" value="0" required></label>
                <label>Status<select name="status"><option>Available</option><option>Low Stock</option><option>Out of Stock</option><option>Discontinued</option></select></label>
                <label class="catalog-wide">Product specifications/details<textarea name="description" required></textarea></label>
                <button class="btn" type="submit">Save Catalog Product</button>
            </form>
        </div>

        <div class="catalog-card">
            <h2>Inventory Tracking</h2>
            <table class="catalog-table">
                <thead><tr><th>Product</th><th>Details</th><th>Price</th><th>Minimum Order</th><th>Quantity</th><th>Restock At</th><th>Status</th><th>Action</th></tr></thead>
                <tbody>
                <%
                    String listSql = "SELECT c.ProductID, p.Name, c.SupplierDescription, c.Price, c.MinimumOrderQuantity, c.Quantity, c.RestockThreshold, c.Status " +
                                     "FROM sproutscout.supplier_catalog c JOIN sproutscout.product p ON c.ProductID = p.ProductID " +
                                     "WHERE c.SupplierEmail = ? ORDER BY p.Name";
                    try (PreparedStatement listStmt = con.prepareStatement(listSql)) {
                        listStmt.setString(1, supplierEmail);
                        try (ResultSet catalogRs = listStmt.executeQuery()) {
                            boolean hasRows = false;
                            while (catalogRs.next()) {
                                hasRows = true;
                %>
                            <tr>
                                <form action="sproutscout-supplier-catalog.jsp" method="post">
                                <input type="hidden" name="action" value="saveCatalog">
                                <td><input name="productName" value="<%= escapeHtml(catalogRs.getString("Name")) %>" required></td>
                                <td><textarea name="description" required><%= escapeHtml(catalogRs.getString("SupplierDescription")) %></textarea></td>
                                <td><input type="number" name="price" min="0" step="0.01" value="<%= catalogRs.getDouble("Price") %>" required></td>
                                <td><input type="number" name="minimumOrderQuantity" min="1" value="<%= catalogRs.getInt("MinimumOrderQuantity") %>" required></td>
                                <td><input type="number" name="quantity" min="0" value="<%= catalogRs.getInt("Quantity") %>" required></td>
                                <td><input type="number" name="restockThreshold" min="0" value="<%= catalogRs.getInt("RestockThreshold") %>" required></td>
                                <td><select name="status"><option <%= "Available".equals(catalogRs.getString("Status")) ? "selected" : "" %>>Available</option><option <%= "Low Stock".equals(catalogRs.getString("Status")) ? "selected" : "" %>>Low Stock</option><option <%= "Out of Stock".equals(catalogRs.getString("Status")) ? "selected" : "" %>>Out of Stock</option><option <%= "Discontinued".equals(catalogRs.getString("Status")) ? "selected" : "" %>>Discontinued</option></select></td>
                                <td class="catalog-actions"><button class="save" type="submit">Save</button></td>
                                </form>
                            </tr>
                            <tr><td colspan="8"><form action="sproutscout-supplier-catalog.jsp" method="post"><input type="hidden" name="action" value="deleteCatalog"><input type="hidden" name="productId" value="<%= catalogRs.getInt("ProductID") %>"><button class="delete" type="submit">Remove <%= escapeHtml(catalogRs.getString("Name")) %></button></form></td></tr>
                <%
                            }
                            if (!hasRows) {
                %>
                            <tr><td colspan="8">No catalog products yet.</td></tr>
                <%
                            }
                        }
                    }
                %>
                </tbody>
            </table>
        </div>
        <%
            } catch (Exception e) {
                out.println("<div class='banner-err'>Catalog error: " + escapeHtml(e.getMessage()) + "</div>");
            }
        %>
    </div>
    <footer class="footer"><p>&copy; 2026 SproutScout. Connecting communities with local farmers markets.</p></footer>
</body>
</html>
