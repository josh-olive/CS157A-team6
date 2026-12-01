<%@ page language="java" contentType="text/html; charset=UTF-8" pageEncoding="UTF-8"%>
<%@ page import="java.sql.*" %>
<%@ page import="java.util.List" %>
<%@ page import="java.util.ArrayList" %>
<!DOCTYPE html>
<html>
<head>
    <meta charset="UTF-8">
    <title>SproutScout - Supplier Portal</title>
    <link rel="stylesheet" href="styles.css">
    <style>
        .portal-container { max-width: 1100px; margin: 24px auto; padding: 0 20px; }
        .portal-grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(340px, 1fr)); gap: 20px; margin-bottom: 28px; }
        .portal-card { background: #fff; border: 1px solid #dce5de; border-radius: 10px; padding: 20px; margin-bottom: 28px; }
        .portal-grid .portal-card { margin-bottom: 0; }
        .portal-card h3 { margin-top: 0; color: #1a4329; }
        .form-row { display: flex; flex-direction: column; gap: 6px; margin-bottom: 12px; }
        .form-row label { font-weight: 600; font-size: 0.9rem; }
        .form-row input, .form-row select, .form-row textarea { padding: 8px 10px; border: 1px solid #cbd5ce; border-radius: 6px; font-family: inherit; }
        .table-scroll { max-height: 280px; overflow-y: auto; border: 1px solid #dce5de; border-radius: 10px; }
        .table-scroll .data-table { border: none; border-radius: 0; margin-bottom: 0; }
        .table-scroll .data-table th { position: sticky; top: 0; z-index: 1; }
        .data-table { width: 100%; border-collapse: collapse; background: #fff; border: 1px solid #dce5de; border-radius: 10px; overflow: hidden; margin-bottom: 24px; }
        .data-table th, .data-table td { padding: 10px 12px; border-bottom: 1px solid #e6ece7; text-align: left; font-size: 0.9rem; }
        .data-table th { background: #f2f6f3; color: #1a4329; }
        .status-badge { padding: 3px 8px; border-radius: 12px; font-size: 0.8rem; font-weight: 600; text-transform: capitalize; }
        .status-pending { background: #fff3cd; color: #7a5800; }
        .status-accepted { background: #d4edda; color: #155724; }
        .status-denied, .status-rejected { background: #f8d7da; color: #721c24; }
        .banner-msg { padding: 12px 16px; border-radius: 8px; margin-bottom: 18px; background: #e6f4ea; color: #1a4329; font-weight: 500; }
        .banner-err { padding: 12px 16px; border-radius: 8px; margin-bottom: 18px; background: #fdecea; color: #8a1c13; font-weight: 500; }
        .inline-form { display: flex; flex-wrap: wrap; gap: 6px; align-items: center; }
        .inline-form select { padding: 5px 8px; border: 1px solid #cbd5ce; border-radius: 5px; font-size: 0.85rem; }
    </style>
</head>
<body>

    <%@ include file="sproutscout-navbar.jsp" %>

    <%
        String portalEmail = (String) session.getAttribute("userEmail");
        String portalRole = (String) session.getAttribute("userType");

        if (portalEmail == null || portalEmail.trim().isEmpty() || (!"Vendor".equals(portalRole) && !"Supplier".equals(portalRole))) {
            response.sendRedirect("sproutscout-home.jsp?error=unauthorized");
            return;
        }

        boolean isVendor = "Vendor".equals(portalRole);
        boolean isSupplier = "Supplier".equals(portalRole);

        String dbUrl = "jdbc:mysql://localhost:3306/sproutscout?autoReconnect=true&useSSL=false";
        String dbUser = "root";
        String dbPass = System.getenv("DB_PASSWORD");

        String statusMsg = null;
        String errorMsg = null;

        Connection con = null;

        try {
            Class.forName("com.mysql.cj.jdbc.Driver");
            con = DriverManager.getConnection(dbUrl, dbUser, dbPass);

            if ("POST".equalsIgnoreCase(request.getMethod())) {
                String action = request.getParameter("action");

                if ("submitRequest".equals(action) && isVendor) {
                    String supplierEmail = request.getParameter("supplierEmail");
                    int productId = Integer.parseInt(request.getParameter("productId"));
                    int quantity = Integer.parseInt(request.getParameter("quantity"));

                    if (quantity <= 0) {
                        response.sendRedirect("sproutscout-supplier-portal.jsp?err=invalid_qty");
                        return;
                    }

                    double unitPrice = 0.00;
                    int availableQuantity = 0;
                    String priceSql = "SELECT st.Price, st.Quantity " +
                                      "FROM sproutscout.supplier s JOIN sproutscout.inventory i ON s.InventoryId = i.InventoryId " +
                                      "JOIN sproutscout.stock st ON i.InventoryId = st.InventoryId " +
                                      "WHERE s.SupplierEmail = ? AND st.ProductID = ?";
                    try (PreparedStatement ppst = con.prepareStatement(priceSql)) {
                        ppst.setString(1, supplierEmail);
                        ppst.setInt(2, productId);
                        try (ResultSet prs = ppst.executeQuery()) {
                            if (prs.next()) {
                                unitPrice = prs.getDouble("Price");
                                availableQuantity = prs.getInt("Quantity");
                            }
                        }
                    }

                    if (availableQuantity == 0 || quantity > availableQuantity) {
                        response.sendRedirect("sproutscout-supplier-portal.jsp?err=invalid_order");
                        return;
                    }

                    int nextRequestId = 401;
                    try (Statement idStmt = con.createStatement();
                         ResultSet idRs = idStmt.executeQuery("SELECT MAX(RequestID) AS MaxId FROM sproutscout.request")) {
                        if (idRs.next()) {
                            int maxId = idRs.getInt("MaxId");
                            if (!idRs.wasNull() && maxId >= 401) {
                                nextRequestId = maxId + 1;
                            }
                        }
                    }

                    String insertSql = "INSERT INTO sproutscout.request " +
                            "(RequestID, SupplierEmail, VendorEmail, Price, Quantity, ProductID, `Date/Time`, Status) " +
                            "VALUES (?, ?, ?, ?, ?, ?, NOW(), 'pending')";
                    try (PreparedStatement ipst = con.prepareStatement(insertSql)) {
                        ipst.setInt(1, nextRequestId);
                        ipst.setString(2, supplierEmail);
                        ipst.setString(3, portalEmail);
                        ipst.setDouble(4, unitPrice);
                        ipst.setInt(5, quantity);
                        ipst.setInt(6, productId);
                        ipst.executeUpdate();
                    }

                    response.sendRedirect("sproutscout-supplier-portal.jsp?msg=request_sent");
                    return;

                } else if ("updateRequestStatus".equals(action) && isSupplier) {
                    int requestId = Integer.parseInt(request.getParameter("requestId"));
                    String newStatus = request.getParameter("status");

                    if ("accepted".equals(newStatus) || "denied".equals(newStatus)) {
                        con.setAutoCommit(false);
                        try {
                            if ("accepted".equals(newStatus)) {
                                String requestSql = "SELECT r.Quantity, r.ProductID, r.Status, i.InventoryId, st.Quantity AS AvailableQuantity " +
                                                    "FROM sproutscout.request r " +
                                                    "JOIN sproutscout.supplier s ON r.SupplierEmail = s.SupplierEmail " +
                                                    "JOIN sproutscout.inventory i ON s.InventoryId = i.InventoryId " +
                                                    "JOIN sproutscout.stock st ON i.InventoryId = st.InventoryId AND r.ProductID = st.ProductID " +
                                                     "WHERE r.RequestID = ? AND r.SupplierEmail = ?";
                                try (PreparedStatement requestStmt = con.prepareStatement(requestSql)) {
                                    requestStmt.setInt(1, requestId);
                                    requestStmt.setString(2, portalEmail);
                                    try (ResultSet requestRs = requestStmt.executeQuery()) {
                                        if (!requestRs.next() || !"pending".equalsIgnoreCase(requestRs.getString("Status"))) {
                                            con.rollback();
                                            response.sendRedirect("sproutscout-supplier-portal.jsp?err=request_unavailable");
                                            return;
                                        }

                                        int requestedQuantity = requestRs.getInt("Quantity");
                                        int inventoryId = requestRs.getInt("InventoryId");
                                        int productId = requestRs.getInt("ProductID");
                                         String acceptSql = "UPDATE sproutscout.request SET Status = 'accepted' " +
                                                            "WHERE RequestID = ? AND SupplierEmail = ? AND Status = 'pending'";
                                         try (PreparedStatement acceptStmt = con.prepareStatement(acceptSql)) {
                                             acceptStmt.setInt(1, requestId);
                                             acceptStmt.setString(2, portalEmail);
                                             if (acceptStmt.executeUpdate() == 0) {
                                                 con.rollback();
                                                 response.sendRedirect("sproutscout-supplier-portal.jsp?err=request_unavailable");
                                                 return;
                                             }
                                         }

                                        try (PreparedStatement stockStmt = con.prepareStatement(
                                                 "UPDATE sproutscout.stock SET Quantity = Quantity - ? " +
                                                 "WHERE InventoryId = ? AND ProductID = ? AND Quantity >= ?")) {
                                            stockStmt.setInt(1, requestedQuantity);
                                            stockStmt.setInt(2, inventoryId);
                                            stockStmt.setInt(3, productId);
                                             stockStmt.setInt(4, requestedQuantity);
                                             if (stockStmt.executeUpdate() == 0) {
                                                 con.rollback();
                                                 response.sendRedirect("sproutscout-supplier-portal.jsp?err=insufficient_stock");
                                                 return;
                                             }
                                        }

                                        try (PreparedStatement inventoryStmt = con.prepareStatement(
                                                "UPDATE sproutscout.inventory SET LastUpdated = CURDATE() WHERE InventoryId = ?")) {
                                            inventoryStmt.setInt(1, inventoryId);
                                            inventoryStmt.executeUpdate();
                                        }
                                    }
                                }
                            }

                            if (!"accepted".equals(newStatus)) {
                                String updSql = "UPDATE sproutscout.request SET Status = ? WHERE RequestID = ? AND SupplierEmail = ? AND Status = 'pending'";
                                try (PreparedStatement upst = con.prepareStatement(updSql)) {
                                    upst.setString(1, newStatus);
                                    upst.setInt(2, requestId);
                                    upst.setString(3, portalEmail);
                                    upst.executeUpdate();
                                }
                            }
                            con.commit();
                        } catch (Exception statusException) {
                            try { con.rollback(); } catch (SQLException ignored) {}
                            throw statusException;
                        } finally {
                            con.setAutoCommit(true);
                        }
                        response.sendRedirect("sproutscout-supplier-portal.jsp?msg=status_updated");
                        return;
                    }
                }
            }

            String msgParam = request.getParameter("msg");
            String errParam = request.getParameter("err");
            if ("request_sent".equals(msgParam)) statusMsg = "Supply request submitted.";
            else if ("status_updated".equals(msgParam)) statusMsg = "Request status updated.";

            if ("invalid_qty".equals(errParam)) errorMsg = "Quantity must be greater than 0.";
            else if ("invalid_order".equals(errParam)) errorMsg = "The requested quantity is above the supplier's available inventory, or the product is unavailable.";
            else if ("insufficient_stock".equals(errParam)) errorMsg = "This request cannot be accepted because there is not enough inventory available.";
            else if ("request_unavailable".equals(errParam)) errorMsg = "This request is no longer pending or could not be found.";

            List<String[]> suppliers = new ArrayList<String[]>();
            try (PreparedStatement spst = con.prepareStatement("SELECT SupplierEmail, Name FROM sproutscout.supplier ORDER BY Name");
                 ResultSet srs = spst.executeQuery()) {
                while (srs.next()) {
                    suppliers.add(new String[] {
                        srs.getString("SupplierEmail"),
                        srs.getString("Name")
                    });
                }
            }

            List<String[]> products = new ArrayList<String[]>();
            String prodListSql;
            if (isSupplier) {
                prodListSql = "SELECT s.SupplierEmail, p.ProductId, p.Name, p.Description, st.Quantity, st.Price " +
                              "FROM sproutscout.supplier s JOIN sproutscout.inventory i ON s.InventoryId = i.InventoryId " +
                              "JOIN sproutscout.stock st ON i.InventoryId = st.InventoryId " +
                              "JOIN sproutscout.product p ON st.ProductID = p.ProductID " +
                              "WHERE s.SupplierEmail = ? ORDER BY p.Name";
            } else {
                prodListSql = "SELECT s.SupplierEmail, p.ProductId, p.Name, p.Description, st.Quantity, st.Price " +
                              "FROM sproutscout.supplier s " +
                              "JOIN sproutscout.inventory i ON s.InventoryId = i.InventoryId " +
                              "JOIN sproutscout.stock st ON i.InventoryId = st.InventoryId " +
                              "JOIN sproutscout.product p ON st.ProductID = p.ProductID " +
                              "ORDER BY s.SupplierEmail, p.Name";
            }
            try (PreparedStatement ppst = con.prepareStatement(prodListSql)) {
                if (isSupplier) {
                    ppst.setString(1, portalEmail);
                }
                try (ResultSet prs = ppst.executeQuery()) {
                while (prs.next()) {
                    int qty = prs.getInt("Quantity");
                    if (prs.wasNull()) {
                        qty = 0;
                    }
                    double price = prs.getDouble("Price");
                    if (prs.wasNull()) {
                        price = 0.00;
                    }
                    products.add(new String[] {
                        prs.getString("SupplierEmail"),
                        String.valueOf(prs.getInt("ProductId")),
                        prs.getString("Name"),
                        prs.getString("Description"),
                        String.valueOf(qty),
                        String.format("%.2f", price)
                    });
                }
                }
            }
    %>

    <div class="portal-container">
        <% if (isVendor) { %>
            <h1 class="title">Supplier Ordering Portal</h1>
            <p class="subtitle">Submit resource requests to suppliers and track their status.</p>
        <% } else { %>
            <h1 class="title">Supplier Ordering Portal</h1>
            <p class="subtitle">Review vendor product requests, update request statuses, and view available products.</p>
        <% } %>

        <% if (statusMsg != null) { %>
            <div class="banner-msg"><%= statusMsg %></div>
        <% } %>
        <% if (errorMsg != null) { %>
            <div class="banner-err"><%= errorMsg %></div>
        <% } %>

        <% if (isVendor) { %>
            <div class="portal-grid">
                <div class="portal-card">
                    <h3>Submit Resource Request</h3>
                    <form action="sproutscout-supplier-portal.jsp" method="post">
                        <input type="hidden" name="action" value="submitRequest" />

                        <div class="form-row">
                            <label for="supplierEmail">Supplier</label>
                            <select id="supplierEmail" name="supplierEmail" required>
                                <option value="" disabled selected>Select a supplier...</option>
                                <% for (String[] s : suppliers) { %>
                                    <option value="<%= s[0] %>"><%= s[1] %> (<%= s[0] %>)</option>
                                <% } %>
                            </select>
                        </div>

                        <div class="form-row">
                            <label for="productId">Resource (Product)</label>
                            <select id="productId" name="productId" required disabled>
                                <option value="" disabled selected>Select a product...</option>
                                <% for (String[] p : products) { %>
                                    <option value="<%= p[1] %>" data-supplier="<%= p[0] %>" hidden><%= p[2] %> ($<%= p[5] %>)</option>
                                <% } %>
                            </select>
                        </div>

                        <div class="form-row">
                            <label for="quantity">Quantity</label>
                            <input type="number" id="quantity" name="quantity" min="1" value="20" required />
                        </div>

                        <button type="submit" class="btn">Send Request</button>
                    </form>
                    <script>
                        const supplierSelect = document.getElementById('supplierEmail');
                        const productSelect = document.getElementById('productId');
                        supplierSelect.addEventListener('change', function () {
                            const selectedSupplier = this.value;
                            productSelect.value = '';
                            productSelect.disabled = !selectedSupplier;
                            Array.from(productSelect.options).forEach(function (option) {
                                if (!option.value) return;
                                option.hidden = option.dataset.supplier !== selectedSupplier;
                            });
                        });
                    </script>
                </div>
            </div>

            <h2>Submitted Requests</h2>
            <table class="data-table">
                <thead>
                    <tr>
                        <th>ID</th>
                        <th>Supplier</th>
                        <th>Product</th>
                        <th>Quantity</th>
                        <th>Price</th>
                        <th>Date/Time</th>
                        <th>Status</th>
                    </tr>
                </thead>
                <tbody>
                    <%
                        String vReqSql = "SELECT a.RequestID, b.Name AS SupplierName, c.Name AS ProductName, " +
                                         "a.Quantity, a.Price, a.`Date/Time`, a.Status " +
                                         "FROM sproutscout.request a " +
                                         "JOIN sproutscout.supplier b ON a.SupplierEmail = b.SupplierEmail " +
                                         "JOIN sproutscout.product c ON a.ProductID = c.ProductID " +
                                         "WHERE a.VendorEmail = ? ORDER BY a.RequestID DESC";
                        try (PreparedStatement vrpst = con.prepareStatement(vReqSql)) {
                            vrpst.setString(1, portalEmail);
                            try (ResultSet vrrs = vrpst.executeQuery()) {
                                boolean anyVendorReq = false;
                                while (vrrs.next()) {
                                    anyVendorReq = true;
                                    String st = vrrs.getString("Status");
                    %>
                                    <tr>
                                        <td>#<%= vrrs.getInt("RequestID") %></td>
                                        <td><%= vrrs.getString("SupplierName") %></td>
                                        <td><%= vrrs.getString("ProductName") %></td>
                                        <td><%= vrrs.getInt("Quantity") %></td>
                                        <td>$<%= String.format("%.2f", vrrs.getDouble("Price")) %></td>
                                        <td><%= vrrs.getString("Date/Time") %></td>
                                        <td><span class="status-badge status-<%= st %>"><%= st %></span></td>
                                    </tr>
                    <%
                                }
                                if (!anyVendorReq) {
                    %>
                                    <tr><td colspan="7">No supply requests submitted yet.</td></tr>
                    <%
                                }
                            }
                        }
                    %>
                </tbody>
            </table>

        <% } else if (isSupplier) { %>
            <div class="portal-card">
                <h3>Available Products</h3>
                <p><a class="btn" href="sproutscout-supplier-catalog.jsp">Manage Wholesale Catalog & Inventory</a></p>
                <div class="table-scroll">
                    <table class="data-table">
                        <thead>
                            <tr><th>Product</th><th>Description</th><th>Stock</th><th>Price</th></tr>
                        </thead>
                        <tbody>
                            <% for (String[] p : products) { %>
                                <tr>
                                    <td><%= p[2] %></td>
                                    <td><%= p[3] %></td>
                                    <td><%= p[4] %></td>
                                    <td>$<%= p[5] %></td>
                                </tr>
                            <% } %>
                        </tbody>
                    </table>
                </div>
            </div>

            <h2>Vendor Product Requests</h2>
            <table class="data-table">
                <thead>
                    <tr>
                        <th>ID</th>
                        <th>Vendor</th>
                        <th>Product</th>
                        <th>Quantity</th>
                        <th>Price</th>
                        <th>Date/Time</th>
                        <th>Status</th>
                    </tr>
                </thead>
                <tbody>
                    <%
                        String sReqSql = "SELECT a.RequestID, b.Name AS VendorName, c.Name AS ProductName, " +
                                         "a.Quantity, a.Price, a.`Date/Time`, a.Status " +
                                         "FROM sproutscout.request a " +
                                         "JOIN sproutscout.vendor b ON a.VendorEmail = b.UserEmail " +
                                         "JOIN sproutscout.product c ON a.ProductID = c.ProductID " +
                                         "WHERE a.SupplierEmail = ? ORDER BY a.RequestID DESC";
                        try (PreparedStatement srpst = con.prepareStatement(sReqSql)) {
                            srpst.setString(1, portalEmail);
                            try (ResultSet srrs = srpst.executeQuery()) {
                                boolean anySupReq = false;
                                while (srrs.next()) {
                                    anySupReq = true;
                                    int reqId = srrs.getInt("RequestID");
                                    String curStatus = srrs.getString("Status");
                    %>
                                    <tr>
                                        <td>#<%= reqId %></td>
                                        <td><%= srrs.getString("VendorName") %></td>
                                        <td><%= srrs.getString("ProductName") %></td>
                                        <td><%= srrs.getInt("Quantity") %></td>
                                        <td>$<%= String.format("%.2f", srrs.getDouble("Price")) %></td>
                                        <td><%= srrs.getString("Date/Time") %></td>
                                        <td>
                                            <% if ("pending".equals(curStatus)) { %>
                                                <form action="sproutscout-supplier-portal.jsp" method="post" class="inline-form">
                                                    <input type="hidden" name="action" value="updateRequestStatus" />
                                                    <input type="hidden" name="requestId" value="<%= reqId %>" />
                                                    <select name="status">
                                                        <option value="accepted">Accept</option>
                                                        <option value="denied">Deny</option>
                                                    </select>
                                                    <button type="submit" class="btn">Update</button>
                                                </form>
                                            <% } else { %>
                                                <span class="status-badge status-<%= curStatus %>"><%= curStatus %></span>
                                            <% } %>
                                        </td>
                                    </tr>
                    <%
                                }
                                if (!anySupReq) {
                    %>
                                    <tr><td colspan="7">No vendor requests assigned to your supplier account yet.</td></tr>
                    <%
                                }
                            }
                        }
                    %>
                </tbody>
            </table>

        <% } %>
    </div>

    <%
        } catch (Exception e) {
            out.println("<div class='banner-err'>Error loading portal: " + e.getMessage() + "</div>");
        } finally {
            if (con != null) try { con.close(); } catch (SQLException ignored) {}
        }
    %>

    <footer class="footer">
        <p>&copy; 2026 SproutScout. Connecting communities with local farmers markets.</p>
    </footer>

</body>
</html>
