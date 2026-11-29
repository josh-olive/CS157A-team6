<%@ page language="java" contentType="text/html; charset=UTF-8" pageEncoding="UTF-8"%>
<%@ page import="java.sql.*" %>
<%@ page import="java.util.List" %>
<%@ page import="java.util.ArrayList" %>
<%!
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
            ensureSupplierFeatureTables(con);

            if ("POST".equalsIgnoreCase(request.getMethod())) {
                String action = request.getParameter("action");

                if ("submitRequest".equals(action) && isVendor) {
                    String supplierEmail = request.getParameter("supplierEmail");
                    int productId = Integer.parseInt(request.getParameter("productId"));
                    int quantity = Integer.parseInt(request.getParameter("quantity"));
                    String frequency = request.getParameter("frequency");
                    boolean partnerRequest = "true".equals(request.getParameter("partnerRequest"));
                    int resupplyThreshold = Integer.parseInt(request.getParameter("resupplyThreshold"));

                    if (quantity <= 0) {
                        response.sendRedirect("sproutscout-supplier-portal.jsp?err=invalid_qty");
                        return;
                    }

                    double unitPrice = 0.00;
                    int minimumOrderQuantity = 1;
                    int availableQuantity = 0;
                    String catalogStatus = "Available";
                    String priceSql = "SELECT Price, MinimumOrderQuantity, Quantity, Status " +
                                      "FROM sproutscout.supplier_catalog WHERE SupplierEmail = ? AND ProductID = ?";
                    try (PreparedStatement ppst = con.prepareStatement(priceSql)) {
                        ppst.setString(1, supplierEmail);
                        ppst.setInt(2, productId);
                        try (ResultSet prs = ppst.executeQuery()) {
                            if (prs.next()) {
                                unitPrice = prs.getDouble("Price");
                                minimumOrderQuantity = prs.getInt("MinimumOrderQuantity");
                                availableQuantity = prs.getInt("Quantity");
                                catalogStatus = prs.getString("Status");
                            }
                        }
                    }

                    if ("Discontinued".equalsIgnoreCase(catalogStatus) || "Out of Stock".equalsIgnoreCase(catalogStatus) ||
                        quantity < minimumOrderQuantity || quantity > availableQuantity) {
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

                    String scheduleSql = "INSERT INTO sproutscout.request_schedule " +
                            "(RequestID, Frequency, AutoResupply, ResupplyThreshold, PartnerRequest) VALUES (?, ?, ?, ?, ?)";
                    try (PreparedStatement scheduleStmt = con.prepareStatement(scheduleSql)) {
                        scheduleStmt.setInt(1, nextRequestId);
                        scheduleStmt.setString(2, frequency == null || frequency.trim().isEmpty() ? "One-time" : frequency);
                        scheduleStmt.setBoolean(3, partnerRequest);
                        scheduleStmt.setInt(4, Math.max(0, resupplyThreshold));
                        scheduleStmt.setBoolean(5, partnerRequest);
                        scheduleStmt.executeUpdate();
                    }

                    if (partnerRequest) {
                        String partnerSql = "INSERT INTO sproutscout.supplier_partners " +
                                "(VendorEmail, SupplierEmail, Status, AutoResupply, ResupplyThreshold, Frequency) " +
                                "VALUES (?, ?, 'Pending', TRUE, ?, ?) " +
                                "ON DUPLICATE KEY UPDATE Status = 'Pending', AutoResupply = TRUE, " +
                                "ResupplyThreshold = VALUES(ResupplyThreshold), Frequency = VALUES(Frequency)";
                        try (PreparedStatement partnerStmt = con.prepareStatement(partnerSql)) {
                            partnerStmt.setString(1, portalEmail);
                            partnerStmt.setString(2, supplierEmail);
                            partnerStmt.setInt(3, Math.max(0, resupplyThreshold));
                            partnerStmt.setString(4, frequency == null || frequency.trim().isEmpty() ? "Monthly" : frequency);
                            partnerStmt.executeUpdate();
                        }
                    }

                    response.sendRedirect("sproutscout-supplier-portal.jsp?msg=request_sent");
                    return;

                } else if ("updateRequestStatus".equals(action) && isSupplier) {
                    int requestId = Integer.parseInt(request.getParameter("requestId"));
                    String newStatus = request.getParameter("status");

                    if ("accepted".equals(newStatus) || "denied".equals(newStatus)) {
                        String updSql = "UPDATE sproutscout.request SET Status = ? WHERE RequestID = ? AND SupplierEmail = ?";
                        try (PreparedStatement upst = con.prepareStatement(updSql)) {
                            upst.setString(1, newStatus);
                            upst.setInt(2, requestId);
                            upst.setString(3, portalEmail);
                            upst.executeUpdate();
                        }
                        response.sendRedirect("sproutscout-supplier-portal.jsp?msg=status_updated");
                        return;
                    }
                } else if ("updatePartnerStatus".equals(action) && isSupplier) {
                    String vendorEmail = request.getParameter("vendorEmail");
                    String newStatus = request.getParameter("status");
                    if ("accepted".equals(newStatus) || "denied".equals(newStatus)) {
                        String partnerStatusSql = "UPDATE sproutscout.supplier_partners SET Status = ? " +
                                "WHERE SupplierEmail = ? AND VendorEmail = ?";
                        try (PreparedStatement partnerStatusStmt = con.prepareStatement(partnerStatusSql)) {
                            partnerStatusStmt.setString(1, newStatus);
                            partnerStatusStmt.setString(2, portalEmail);
                            partnerStatusStmt.setString(3, vendorEmail);
                            partnerStatusStmt.executeUpdate();
                        }
                        response.sendRedirect("sproutscout-supplier-portal.jsp?msg=partner_updated");
                        return;
                    }
                }
            }

            String msgParam = request.getParameter("msg");
            String errParam = request.getParameter("err");
            if ("request_sent".equals(msgParam)) statusMsg = "Supply request submitted.";
            else if ("status_updated".equals(msgParam)) statusMsg = "Request status updated.";
            else if ("partner_updated".equals(msgParam)) statusMsg = "Partner resupply request updated.";

            if ("invalid_qty".equals(errParam)) errorMsg = "Quantity must be greater than 0.";
            else if ("invalid_order".equals(errParam)) errorMsg = "The requested quantity is below the supplier minimum, above available inventory, or the product is unavailable.";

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
                prodListSql = "SELECT p.ProductId, p.Name, c.SupplierDescription AS Description, c.Quantity, c.Price " +
                              "FROM sproutscout.supplier_catalog c " +
                              "JOIN sproutscout.product p ON c.ProductID = p.ProductID " +
                              "WHERE c.SupplierEmail = ? ORDER BY p.Name";
            } else {
                prodListSql = "SELECT a.ProductId, a.Name, a.Description, b.Quantity, b.Price " +
                              "FROM sproutscout.product a " +
                              "LEFT JOIN sproutscout.stock b ON a.ProductID = b.ProductID " +
                              "ORDER BY a.Name";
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
                            <select id="productId" name="productId" required>
                                <option value="" disabled selected>Select a product...</option>
                                <% for (String[] p : products) { %>
                                    <option value="<%= p[0] %>"><%= p[1] %> ($<%= p[4] %>)</option>
                                <% } %>
                            </select>
                        </div>

                        <div class="form-row">
                            <label for="quantity">Quantity</label>
                            <input type="number" id="quantity" name="quantity" min="1" value="20" required />
                        </div>

                        <div class="form-row">
                            <label for="frequency">Request frequency</label>
                            <select id="frequency" name="frequency" required>
                                <option value="One-time">One-time</option>
                                <option value="Weekly">Weekly</option>
                                <option value="Biweekly">Biweekly</option>
                                <option value="Monthly">Monthly</option>
                            </select>
                        </div>

                        <div class="form-row">
                            <label for="resupplyThreshold">Automatic resupply threshold</label>
                            <input type="number" id="resupplyThreshold" name="resupplyThreshold" min="0" value="0" required />
                        </div>

                        <div class="form-row">
                            <label><input type="checkbox" name="partnerRequest" value="true" /> Send partner request for automated resupply</label>
                        </div>

                        <button type="submit" class="btn">Send Request</button>
                    </form>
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
                        <th>Frequency</th>
                        <th>Auto Resupply</th>
                        <th>Status</th>
                    </tr>
                </thead>
                <tbody>
                    <%
                        String vReqSql = "SELECT a.RequestID, b.Name AS SupplierName, c.Name AS ProductName, " +
                                         "a.Quantity, a.Price, a.`Date/Time`, a.Status, d.Frequency, d.AutoResupply " +
                                         "FROM sproutscout.request a " +
                                         "JOIN sproutscout.supplier b ON a.SupplierEmail = b.SupplierEmail " +
                                         "JOIN sproutscout.product c ON a.ProductID = c.ProductID " +
                                         "LEFT JOIN sproutscout.request_schedule d ON a.RequestID = d.RequestID " +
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
                                        <td><%= vrrs.getString("Frequency") != null ? vrrs.getString("Frequency") : "One-time" %></td>
                                        <td><%= vrrs.getBoolean("AutoResupply") ? "Yes" : "No" %></td>
                                        <td><span class="status-badge status-<%= st %>"><%= st %></span></td>
                                    </tr>
                    <%
                                }
                                if (!anyVendorReq) {
                    %>
                                    <tr><td colspan="9">No supply requests submitted yet.</td></tr>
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
                                    <td><%= p[1] %></td>
                                    <td><%= p[2] %></td>
                                    <td><%= p[3] %></td>
                                    <td>$<%= p[4] %></td>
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

            <h2>Automated Vendor Resupply Partnerships</h2>
            <table class="data-table">
                <thead>
                    <tr><th>Vendor</th><th>Frequency</th><th>Threshold</th><th>Automatic Resupply</th><th>Status</th><th>Action</th></tr>
                </thead>
                <tbody>
                    <%
                        String partnerSql = "SELECT VendorEmail, Status, AutoResupply, ResupplyThreshold, Frequency " +
                                            "FROM sproutscout.supplier_partners WHERE SupplierEmail = ? ORDER BY RequestedAt DESC";
                        try (PreparedStatement partnerStmt = con.prepareStatement(partnerSql)) {
                            partnerStmt.setString(1, portalEmail);
                            try (ResultSet partnerRs = partnerStmt.executeQuery()) {
                                boolean hasPartners = false;
                                while (partnerRs.next()) {
                                    hasPartners = true;
                                    String partnerStatus = partnerRs.getString("Status");
                                    String partnerVendor = partnerRs.getString("VendorEmail");
                    %>
                                    <tr>
                                        <td><%= partnerVendor %></td>
                                        <td><%= partnerRs.getString("Frequency") %></td>
                                        <td><%= partnerRs.getInt("ResupplyThreshold") %></td>
                                        <td><%= partnerRs.getBoolean("AutoResupply") ? "Yes" : "No" %></td>
                                        <td><span class="status-badge status-<%= partnerStatus.toLowerCase() %>"><%= partnerStatus %></span></td>
                                        <td>
                                            <% if ("Pending".equalsIgnoreCase(partnerStatus)) { %>
                                                <form action="sproutscout-supplier-portal.jsp" method="post" class="inline-form">
                                                    <input type="hidden" name="action" value="updatePartnerStatus" />
                                                    <input type="hidden" name="vendorEmail" value="<%= partnerVendor %>" />
                                                    <select name="status"><option value="accepted">Accept</option><option value="denied">Deny</option></select>
                                                    <button type="submit" class="btn">Update</button>
                                                </form>
                                            <% } else { %>
                                                <span class="status-badge status-<%= partnerStatus.toLowerCase() %>"><%= partnerStatus %></span>
                                            <% } %>
                                        </td>
                                    </tr>
                    <%
                                }
                                if (!hasPartners) {
                    %>
                                    <tr><td colspan="6">No automated resupply partnerships yet.</td></tr>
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
