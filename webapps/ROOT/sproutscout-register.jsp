<%@ page language="java" contentType="text/html; charset=UTF-8" pageEncoding="UTF-8"%>
<%@ page import="java.sql.*, java.time.LocalDate" %>
<%
String errorMsg = null;
if ("POST".equalsIgnoreCase(request.getMethod())) {
	String userType = request.getParameter("userType");
	String email = request.getParameter("email");
	String password = request.getParameter("password");
	String firstName = request.getParameter("firstName");
	String lastName = request.getParameter("lastName");
	String address = request.getParameter("address");
	String vendorName = request.getParameter("vendorName");
	String vendorType = request.getParameter("vendorType");
	String supplierName = request.getParameter("supplierName");
	
	String dbUrl = "jdbc:mysql://localhost:3306/sproutscout?autoReconnect=true&useSSL=false";
	String dbUser = "root";
	String dbPass = System.getenv("DB_PASSWORD");
	
	Connection con = null;
	PreparedStatement stmtUser = null;
	PreparedStatement stmtSubclass = null;
	
	try {
		Class.forName("com.mysql.cj.jdbc.Driver");
		con = DriverManager.getConnection(dbUrl, dbUser, dbPass);
		con.setAutoCommit(false);
		
		String userSql = "INSERT INTO user (Email, Password, FirstName, LastName, Address, UserType) VALUES (?, ?, ?, ?, ?, ?)";
		stmtUser = con.prepareStatement(userSql);
		stmtUser.setString(1, email);
		stmtUser.setString(2, password);
		stmtUser.setString(3, firstName);
		stmtUser.setString(4, lastName);
		stmtUser.setString(5, address);
		stmtUser.setString(6, userType);
		stmtUser.executeUpdate();
		
		int nextInventoryId = 1;
		try (Statement st = con.createStatement();
			 ResultSet rs = st.executeQuery("SELECT InventoryID FROM inventory ORDER BY InventoryID DESC LIMIT 1")) {
			if (rs.next()) {
				nextInventoryId = rs.getInt(1) + 1;
			}
		}
		
		String subclassSql = "";
		String subclassEmail = email;
		if ("Customer".equals(userType)) {
			subclassSql = "INSERT INTO customer (CustomerEmail) VALUES (?)";
			stmtSubclass = con.prepareStatement(subclassSql);
			stmtSubclass.setString(1, subclassEmail);
		} else if ("Vendor".equals(userType)) {
			int subclassInventoryId = nextInventoryId;
			try (PreparedStatement stmtInv = con.prepareStatement("INSERT INTO inventory (InventoryID, LastUpdated) VALUES (?, ?)")) {
				stmtInv.setInt(1, subclassInventoryId);
				stmtInv.setDate(2, java.sql.Date.valueOf(LocalDate.now()));
				stmtInv.executeUpdate();
			}
			subclassSql = "INSERT INTO vendor (UserEmail, Name, Type, Description, InventoryId) VALUES (?, ?, ?, ?, ?)";
			stmtSubclass = con.prepareStatement(subclassSql);
			stmtSubclass.setString(1, subclassEmail);
			stmtSubclass.setString(2, vendorName);
			stmtSubclass.setString(3, vendorType);
			stmtSubclass.setNull(4, Types.LONGVARCHAR);
			stmtSubclass.setInt(5, subclassInventoryId);
		} else if ("Supplier".equals(userType)) {
			int subclassInventoryId = nextInventoryId;
			try (PreparedStatement stmtInv = con.prepareStatement("INSERT INTO inventory (InventoryID, LastUpdated) VALUES (?, ?)")) {
				stmtInv.setInt(1, subclassInventoryId);
				stmtInv.setDate(2, java.sql.Date.valueOf(LocalDate.now()));
				stmtInv.executeUpdate();
			}
			subclassSql = "INSERT INTO supplier (SupplierEmail, Name, InventoryId) VALUES (?, ?, ?)";
			stmtSubclass = con.prepareStatement(subclassSql);
			stmtSubclass.setString(1, subclassEmail);
			stmtSubclass.setString(2, supplierName);
			stmtSubclass.setInt(3, subclassInventoryId);
		} else {
			throw new IllegalArgumentException("Invalid account type.");
		}
		stmtSubclass.executeUpdate();
		
		con.commit();
		response.sendRedirect("sproutscout-home.jsp");
		return;
	} catch (Exception e) {
		if (con != null) {
			try { con.rollback(); } catch (SQLException ignored) {}
		}
		errorMsg = e.getMessage();
	} finally {
		if (stmtSubclass != null) try { stmtSubclass.close(); } catch(SQLException ignored) {}
		if (stmtUser != null) try { stmtUser.close(); } catch(SQLException ignored) {}
		if (con != null) try { con.close(); } catch(SQLException ignored) {}
	}
}
%>
<!DOCTYPE html>
<html>
	<head>
		<meta charset="UTF-8">
		<title>Create Account — SproutScout</title>
		<link rel="stylesheet" href="styles.css">
	</head>
	<body>
		<div class="register-container">
			<h2 class="title">Create your account</h2>
			<p class="subtitle">Join the SproutScout community</p>
			
			<% if (errorMsg != null) { %>
				<div class="error-banner">
					<strong>Error processing request:</strong> <%= errorMsg %>
				</div>
			<% } %>
			
			<form action="" method="post">
				
				<label for="userType">Account Type</label>
				<select name="userType" id="userType" required onchange="toggleSubclassField()">
					<option value="" disabled selected>Select your account type...</option>
					<option value="Customer">Customer</option>
					<option value="Vendor">Vendor</option>
					<option value="Supplier">Supplier</option>
				</select>
				
				<div id="subclassArea" class="dynamic-field-box" style="display: none;">
					<div id="nameArea" style="display: none;">
						<label for="vendorName">Vendor Name</label>
						<input type="text" name="vendorName" id="vendorName" placeholder="Enter vendor name" />
					</div>
					
					<div id="typeArea" style="display: none;">
						<label for="vendorType">Type</label>
						<input type="text" name="vendorType" id="vendorType" placeholder="e.g., Fresh Produce, Bakery & Sweets" />
					</div>
					
					<div id="supplierNameArea" style="display: none;">
						<label for="supplierName">Supplier Name</label>
						<input type="text" name="supplierName" id="supplierName" placeholder="Enter supplier name" />
					</div>
				</div>
				
				<div class="name-group">
					<div>
						<label for="firstName">First Name</label>
						<input type="text" name="firstName" id="firstName" placeholder="Jane" required />
					</div>
					<div>
						<label for="lastName">Last Name</label>
						<input type="text" name="lastName" id="lastName" placeholder="Doe" required />
					</div>
				</div>
				
				<label for="email">Email Address</label>
				<input type="email" name="email" id="email" placeholder="jane.doe@example.com" required />
				
				<label for="password">Password</label>
				<input type="password" name="password" id="password" placeholder="••••••••" required />
				
				<label for="address">Address</label>
				<input type="text" name="address" id="address" placeholder="123 Main St, San Jose, CA" required />
				
				<button type="submit" class="btn-submit">Register Account</button>
				
				<a href="sproutscout-home.jsp" class="back-link">Already have an account? Log in</a>
			</form>
		</div>
		<script>
		function toggleSubclassField() {
			var userTypeSelect = document.getElementById("userType");
			var subclassArea = document.getElementById("subclassArea");
			var nameArea = document.getElementById("nameArea");
			var vendorNameInput = document.getElementById("vendorName");
			var typeArea = document.getElementById("typeArea");
			var vendorTypeInput = document.getElementById("vendorType");
			var supplierNameArea = document.getElementById("supplierNameArea");
			var supplierNameInput = document.getElementById("supplierName");
			var selectedValue = userTypeSelect.value;
			
			subclassArea.style.display = "none";
			nameArea.style.display = "none";
			vendorNameInput.required = false;
			typeArea.style.display = "none";
			vendorTypeInput.required = false;
			supplierNameArea.style.display = "none";
			supplierNameInput.required = false;
			
			if (selectedValue === "Vendor") {
				subclassArea.style.display = "block";
				nameArea.style.display = "block";
				vendorNameInput.required = true;
				typeArea.style.display = "block";
				vendorTypeInput.required = true;
			} else if (selectedValue === "Supplier") {
				subclassArea.style.display = "block";
				supplierNameArea.style.display = "block";
				supplierNameInput.required = true;
			}
		}
		</script>
	</body>
</html>