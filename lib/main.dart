import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'firebase_options.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'dart:math';
import 'dart:async'; // สำหรับ StreamSubscription
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';
import 'dart:io';
import 'package:image_picker/image_picker.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';

// ==========================================
// 🔥 [DEVELOPER SETTINGS] แก้ไขตรงนี้ได้เลย
// ==========================================
const double MAX_ZOOM_LEVEL = 18.0;      // ซูมเข้าได้สูงสุด (เลขมากยิ่งใกล้)
const double MIN_ZOOM_LEVEL = 14.0;       // ซูมออกได้ต่ำสุด (เลขน้อยยิ่งไกล)
const bool ROTATE_WITH_PHONE = true;     // ให้แผนที่หันตามทิศที่มือถือหันไปหรือไม่
const bool LOCK_CAMERA_TO_USER = true;   // ล็อคกล้องให้ตัวเราอยู่กลางจอเสมอหรือไม่
// ==========================================

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    }
  } catch (e) {
    print("Firebase init error: $e");
  }
  runApp(const MyMapApp());
}

String generateGroupCode() {
  const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
  final rnd = Random();
  int length = 6 + rnd.nextInt(3);
  return String.fromCharCodes(Iterable.generate(
      length, (_) => chars.codeUnitAt(rnd.nextInt(chars.length))));
}

class MyMapApp extends StatelessWidget {
  const MyMapApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'GeoNote',
      theme: ThemeData(primarySwatch: Colors.blue),
      home: StreamBuilder<User?>(
        stream: FirebaseAuth.instance.authStateChanges(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Scaffold(body: Center(child: CircularProgressIndicator()));
          }
          if (snapshot.hasData) {
            return const GroupListPage();
          }
          return const LoginPage();
        },
      ),
    );
  }
}

// --- หน้า Login ---
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(30.0),
        child: SingleChildScrollView(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox(height: 80),
              const Icon(Icons.location_on, size: 80, color: Colors.blue),
              const Text("GeoNote",
                  style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),
              const SizedBox(height: 30),
              TextField(
                  controller: _emailController,
                  decoration: const InputDecoration(
                      labelText: "Email", border: OutlineInputBorder())),
              const SizedBox(height: 15),
              TextField(
                  controller: _passwordController,
                  obscureText: true,
                  decoration: const InputDecoration(
                      labelText: "Password", border: OutlineInputBorder())),
              const SizedBox(height: 25),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  onPressed: () async {
                    try {
                      await FirebaseAuth.instance.signInWithEmailAndPassword(
                        email: _emailController.text.trim(),
                        password: _passwordController.text.trim(),
                      );
                    } catch (e) {
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text("เข้าสู่ระบบไม่สำเร็จ: $e"))
                      );
                    }
                  },
                  child: const Text("เข้าสู่ระบบ"),
                ),
              ),
              TextButton(
                  onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (context) => const RegisterPage())),
                  child: const Text("ยังไม่มีบัญชี? สมัครสมาชิก")),
              TextButton(
                  onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (context) => const ForgotPasswordPage())),
                  child: const Text("ลืมรหัสผ่าน?")),
            ],
          ),
        ),
      ),
    );
  }
}

// --- หน้าสมัครสมาชิก ---
class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});
  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _usernameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  // ✅ 1. เพิ่ม Controller สำหรับยืนยันรหัสผ่าน
  final _confirmPasswordController = TextEditingController();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("สร้างบัญชีใหม่")),
      body: Padding(
        padding: const EdgeInsets.all(30.0),
        child: SingleChildScrollView(
          child: Column(
            children: [
              TextField(
                  controller: _usernameController,
                  decoration: const InputDecoration(
                      labelText: "ชื่อของคุณ (Username)",
                      border: OutlineInputBorder())),
              const SizedBox(height: 15),
              TextField(
                  controller: _emailController,
                  decoration: const InputDecoration(
                      labelText: "Email", border: OutlineInputBorder())),
              const SizedBox(height: 15),
              TextField(
                  controller: _passwordController,
                  obscureText: true,
                  decoration: const InputDecoration(
                      labelText: "Password (6 ตัวขึ้นไป)",
                      border: OutlineInputBorder())),
              const SizedBox(height: 15),
              // ✅ 2. เพิ่มช่องกรอก Confirm Password ใน UI
              TextField(
                  controller: _confirmPasswordController,
                  obscureText: true,
                  decoration: const InputDecoration(
                      labelText: "ยืนยันรหัสผ่าน",
                      border: OutlineInputBorder())),
              const SizedBox(height: 25),
              SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                      onPressed: () async {
                        // ✅ 3. เช็คเงื่อนไขเบื้องต้นก่อนส่งไป Firebase
                        String p1 = _passwordController.text.trim();
                        String p2 = _confirmPasswordController.text.trim();

                        if (_usernameController.text.isEmpty || _emailController.text.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text("กรุณากรอกข้อมูลให้ครบทุกช่อง"), backgroundColor: Colors.orange)
                          );
                          return;
                        }

                        if (p1 != p2) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text("รหัสผ่านไม่ตรงกัน!"), backgroundColor: Colors.redAccent)
                          );
                          return;
                        }

                        if (p1.length < 6) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text("รหัสผ่านต้องมี 6 ตัวขึ้นไป"), backgroundColor: Colors.orange)
                          );
                          return;
                        }

                        try {
                          UserCredential userCredential = await FirebaseAuth.instance
                              .createUserWithEmailAndPassword(
                                  email: _emailController.text.trim(),
                                  password: p1);
                          
                          await userCredential.user?.updateDisplayName(_usernameController.text.trim());
                          
                          await FirebaseFirestore.instance.collection('users').doc(userCredential.user!.uid).set({
                            'username': _usernameController.text.trim(),
                            'email': _emailController.text.trim(),
                            'uid': userCredential.user!.uid,
                            'profileImage': "",
                            'createdAt': FieldValue.serverTimestamp(),
                          });
                          
                          if (!mounted) return;
                          Navigator.pop(context);
                        } catch (e) {
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text("สมัครพลาด: $e"), backgroundColor: Colors.red)
                          );
                        }
                      },
                      child: const Text("ยืนยันการสมัครสมาชิก"))),
            ],
          ),
        ),
      ),
    );
  }
}

// --- หน้าลืมรหัสผ่าน ---
class ForgotPasswordPage extends StatefulWidget {
  const ForgotPasswordPage({super.key});
  @override
  State<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends State<ForgotPasswordPage> {
  final _emailController = TextEditingController();
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("กู้คืนรหัสผ่าน")),
      body: Padding(
        padding: const EdgeInsets.all(30.0),
        child: Column(children: [
          const Text("กรอก Email เพื่อรับลิงก์รีเซ็ต"),
          const SizedBox(height: 20),
          TextField(
              controller: _emailController,
              decoration: const InputDecoration(
                  labelText: "Email", border: OutlineInputBorder())),
          const SizedBox(height: 20),
          SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                  onPressed: () async {
                    try {
                      await FirebaseAuth.instance.sendPasswordResetEmail(
                          email: _emailController.text.trim());
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                          content: Text("ส่งลิงก์ไปที่ Email แล้ว!")));
                    } catch (e) {
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text("ส่งไม่ได้: $e"))
                      );
                    }
                  },
                  child: const Text("ส่งลิงก์รีเซ็ต"))),
        ]),
      ),
    );
  }
}

// --- หน้าเมนูหลัก: รายการกลุ่ม ---
class GroupListPage extends StatefulWidget {
  const GroupListPage({super.key});
  @override
  State<GroupListPage> createState() => _GroupListPageState();
}

class _GroupListPageState extends State<GroupListPage> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  
  // ✅ 1. เพิ่ม Controller สำหรับการค้นหา
  final TextEditingController _searchController = TextEditingController();
  String _searchText = "";

  @override
  void initState() {
    super.initState();
    // ✅ 2. ดักฟังการพิมพ์เพื่อให้ UI อัปเดตตอนค้นหา
    _searchController.addListener(() {
      setState(() {
        _searchText = _searchController.text.toLowerCase();
      });
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    User? user = _auth.currentUser;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.black),
        title: const Text("Geonote",
            style: TextStyle(
                color: Colors.black,
                fontSize: 32,
                fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (context) => const AddGroupPage())),
            icon: const Icon(Icons.add, color: Colors.black, size: 35),
          ),
        ],
      ),
      body: Column(
        children: [
          // ✅ 3. เพิ่มส่วน Search Bar UI
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: "ค้นหาชื่อกลุ่ม...",
                prefixIcon: const Icon(Icons.search, color: Colors.blueAccent),
                suffixIcon: _searchText.isNotEmpty 
                    ? IconButton(icon: const Icon(Icons.clear), onPressed: () => _searchController.clear()) 
                    : null,
                filled: true,
                fillColor: Colors.grey[100],
                contentPadding: const EdgeInsets.symmetric(vertical: 0),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),

          // ส่วนแสดงรายการกลุ่ม
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: _firestore
                  .collection('groups')
                  .where('members', arrayContains: user?.uid)
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                  return const Center(child: Text('No groups joined yet.', 
                    style: TextStyle(color: Colors.grey)));
                }

                // ✅ 4. กรองข้อมูลจากคำค้นหา (Search Logic)
                var filteredDocs = snapshot.data!.docs.where((doc) {
                  var data = doc.data() as Map<String, dynamic>;
                  String name = (data['name'] ?? "").toString().toLowerCase();
                  return name.contains(_searchText);
                }).toList();

                if (filteredDocs.isEmpty) {
                  return const Center(child: Text('ไม่พบกลุ่มที่ค้นหา', style: TextStyle(color: Colors.grey)));
                }

                return ListView.builder(
                  padding: const EdgeInsets.only(top: 5, bottom: 80),
                  itemCount: filteredDocs.length,
                  itemBuilder: (context, index) {
                    var groupDoc = filteredDocs[index];
                    Map<String, dynamic> groupData = groupDoc.data() as Map<String, dynamic>;
                    String groupName = groupData.containsKey('name') ? groupData['name'] : 'Unnamed Group';

                    return Container(
                      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(15),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.05),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                        leading: CircleAvatar(
                          backgroundColor: Colors.blueAccent.withOpacity(0.1),
                          backgroundImage: (groupData.containsKey('groupImage') && groupData['groupImage'] != "")
                              ? NetworkImage(groupData['groupImage'])
                              : null,
                          child: (!groupData.containsKey('groupImage') || groupData['groupImage'] == "")
                              ? const Icon(Icons.group, color: Colors.blueAccent)
                              : null,
                        ),
                        title: Text(
                          groupName,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: Colors.black87,
                          ),
                        ),
                        trailing: const Icon(Icons.arrow_forward_ios, size: 16, color: Colors.grey),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => MapPage(
                                groupId: groupDoc.id,
                                groupName: groupName,
                              ),
                            ),
                          );
                        },
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
      bottomNavigationBar: BottomAppBar(
        color: Colors.white,
        elevation: 20,
        child: SizedBox(
          height: 60,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              IconButton(
                icon: const Icon(Icons.home, color: Colors.blueAccent, size: 30),
                onPressed: () {},
              ),
              IconButton(
                icon: const Icon(Icons.menu, color: Colors.grey, size: 30),
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => const MenuPage()),
                  ).then((_) => setState(() {}));
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// --- หน้า Profile ---
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final user = FirebaseAuth.instance.currentUser;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Profile"),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        elevation: 0,
      ),
      body: Center(
        child: Column(
          children: [
            const SizedBox(height: 20),
            // ✅ แก้ไข: แสดงรูปภาพจริงจาก Firebase Auth
            CircleAvatar(
              radius: 50,
              backgroundColor: Colors.grey[200],
              backgroundImage: (user?.photoURL != null && user!.photoURL!.isNotEmpty)
                  ? NetworkImage(user!.photoURL!)
                  : null,
              child: (user?.photoURL == null || user!.photoURL!.isEmpty)
                  ? const Icon(Icons.person, size: 50, color: Colors.grey)
                  : null,
            ),
            const SizedBox(height: 10),
            Text(
              user?.displayName ?? "No Name",
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            Text(
              user?.email ?? "No Email",
              style: const TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 30),
            ListTile(
              leading: const Icon(Icons.edit),
              title: const Text("Edit Profile"),
              trailing: const Icon(Icons.arrow_forward_ios, size: 16),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const EditProfilePage()),
                ).then((value) {
                  // ✅ ถ้าได้รับค่ากลับมาเป็น true (จากการ Navigator.pop(context, true))
                  if (value == true) {
                    setState(() {
                      // สั่งให้ Build ใหม่เพื่อดึงค่าล่าสุดจาก FirebaseAuth.instance.currentUser
                    });
                  }
                });
              },
            ),
          ],
        ),
      ),
    );
  }
}

// --- หน้า Edit Profile ---
// ค้นหาคลาส EditProfilePage เดิมแล้ววางทับด้วยโค้ดนี้ครับ
class EditProfilePage extends StatefulWidget {
  const EditProfilePage({super.key});

  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends State<EditProfilePage> {
  final user = FirebaseAuth.instance.currentUser;
  final _nameCtrl = TextEditingController();
  File? _image;
  final _picker = ImagePicker();
  bool _isUploading = false; // ตัวแปรเช็คสถานะการอัปโหลด

  // ==========================================
  // ☁️ [CLOUDINARY SETTINGS]
  // ==========================================
  final String cloudName = "dh4lk2lo5"; // แทนที่ด้วย Cloud Name ของคุณ
  final String uploadPreset = "geonote_preset";  // แทนที่ด้วย Unsigned Upload Preset ของคุณ
  // ==========================================

  @override
  void initState() {
    super.initState();
    _nameCtrl.text = user?.displayName ?? "";
  }

  // ฟังก์ชันเลือกรูปจาก Gallery
  Future<void> _pickImage() async {
    final pickedFile = await _picker.pickImage(source: ImageSource.gallery);
    if (pickedFile != null) {
      setState(() {
        _image = File(pickedFile.path);
      });
    }
  }

  // ฟังก์ชันอัปโหลดรูปไปยัง Cloudinary
  Future<String?> _uploadToCloudinary(File imageFile) async {
    try {
      final url = Uri.parse('https://api.cloudinary.com/v1_1/$cloudName/image/upload');
      
      final request = http.MultipartRequest('POST', url)
        ..fields['upload_preset'] = uploadPreset
        ..files.add(await http.MultipartFile.fromPath('file', imageFile.path));

      final response = await request.send();
      if (response.statusCode == 200) {
        final responseData = await response.stream.toBytes();
        final responseString = String.fromCharCodes(responseData);
        final jsonMap = jsonDecode(responseString);
        return jsonMap['secure_url']; // คืนค่า URL ที่ใช้งานได้ทั่วโลก
      } else {
        debugPrint("Cloudinary Error: ${response.statusCode}");
        return null;
      }
    } catch (e) {
      debugPrint("Upload Exception: $e");
      return null;
    }
  }

  // ฟังก์ชันบันทึกการเปลี่ยนแปลง
  Future<void> _update() async {
    if (_nameCtrl.text.trim().isEmpty) return;
    setState(() => _isUploading = true);

    try {
      String? finalPhotoUrl = user?.photoURL;
      if (_image != null) {
        final uploadedUrl = await _uploadToCloudinary(_image!);
        if (uploadedUrl != null) finalPhotoUrl = uploadedUrl;
      }

      await user?.updateDisplayName(_nameCtrl.text.trim());
      if (finalPhotoUrl != null) {
        await user?.updatePhotoURL(finalPhotoUrl);
      }

      await FirebaseFirestore.instance.collection('users').doc(user!.uid).update({
        'username': _nameCtrl.text.trim(),
        'profileImage': finalPhotoUrl ?? "", // ✅ บันทึกลงฟิลด์ profileImage
      });

      // ✅ บังคับให้ Firebase Reload ข้อมูลใหม่ใน Memory ทันที
      await user?.reload(); 

      if (mounted) {
        // ✅ ส่งค่า true กลับไปบอกหน้า ProfilePage ว่ามีการเปลี่ยนแปลง
        Navigator.pop(context, true); 
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Profile updated successfully!")),
        );
      }
    } catch (e) {
      debugPrint("Update Profile Error: $e");
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        leadingWidth: 80,
        leading: TextButton(
    // ปรับสไตล์ปุ่มเล็กน้อยเพื่อให้ชิดซ้าย
          style: TextButton.styleFrom(
            padding: const EdgeInsets.only(left: 15),
            alignment: Alignment.centerLeft,
          ),
          onPressed: _isUploading ? null : () => Navigator.pop(context),
          // 2. เพิ่ม maxLines และ softWrap เพื่อป้องกันการตัดบรรทัด (เผื่อไว้)
          child: const Text(
            "Cancel",
            maxLines: 1,
            softWrap: false,
            style: TextStyle(color: Colors.red, fontSize: 16),
          ),
        ),
        title: const Text("Edit Profile", 
          style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
        actions: [
          _isUploading
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 15),
                    child: SizedBox(width: 20, height: 20, 
                      child: CircularProgressIndicator(strokeWidth: 2)),
                  ),
                )
              : TextButton(
                  onPressed: _update,
                  child: const Text("Confirm", 
                    style: TextStyle(color: Colors.blue, fontSize: 16, fontWeight: FontWeight.bold)),
                )
        ],
        backgroundColor: Colors.white,
        elevation: 0.5,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(30),
        child: Column(
          children: [
            // ส่วนแสดง/เลือกรูปภาพ
            GestureDetector(
              onTap: _isUploading ? null : _pickImage,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CircleAvatar(
                    radius: 60,
                    backgroundColor: Colors.grey[200],
                    backgroundImage: _image != null
                        ? FileImage(_image!) // แสดงรูปที่เพิ่งเลือก
                        : (user?.photoURL != null 
                            ? NetworkImage(user!.photoURL!) // แสดงรูปเดิมจาก Cloud
                            : null) as ImageProvider?,
                    child: (_image == null && user?.photoURL == null)
                        ? const Icon(Icons.person, size: 60, color: Colors.grey)
                        : null,
                  ),
                  Positioned(
                    bottom: 0,
                    right: 0,
                    child: CircleAvatar(
                      backgroundColor: Colors.blueAccent,
                      radius: 18,
                      child: const Icon(Icons.camera_alt, size: 18, color: Colors.white),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            const Text("Tap to change photo", style: TextStyle(color: Colors.grey)),
            const SizedBox(height: 40),
            // ช่องกรอกชื่อ
            TextField(
              controller: _nameCtrl,
              enabled: !_isUploading,
              decoration: const InputDecoration(
                labelText: "Display Name",
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.person_outline),
              ),
            ),
            const SizedBox(height: 20),
            // แสดง Email (แก้ไขไม่ได้)
            TextField(
              controller: TextEditingController(text: user?.email),
              enabled: false,
              decoration: const InputDecoration(
                labelText: "Email Address",
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.email_outlined),
                fillColor: Color(0xFFF5F5F5),
                filled: true,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class AddGroupPage extends StatelessWidget {
  const AddGroupPage({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          elevation: 0,
          backgroundColor: Colors.transparent,
          leading: const BackButton(color: Colors.black)),
      body: Column(children: [
        const SizedBox(height: 20),
        const Text("Add Group",
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
        const SizedBox(height: 50),
        _buildButton(context, "Join Group", const JoinGroupPage()),
        const SizedBox(height: 20),
        _buildButton(context, "Create Group", const CreateGroupPage()),
      ]),
    );
  }
  Widget _buildButton(BuildContext context, String title, Widget page) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 40),
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
            backgroundColor: Colors.grey[300],
            foregroundColor: Colors.black,
            minimumSize: const Size(double.infinity, 55),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(15))),
        onPressed: () => Navigator.push(
            context, MaterialPageRoute(builder: (context) => page)),
        child: Text(title, style: const TextStyle(fontSize: 18)),
      ),
    );
  }
}

class JoinGroupPage extends StatefulWidget {
  const JoinGroupPage({super.key});
  @override
  State<JoinGroupPage> createState() => _JoinGroupPageState();
}

class _JoinGroupPageState extends State<JoinGroupPage> {
  final _codeController = TextEditingController();
  Future<void> _join() async {
    final String code = _codeController.text.trim();
    final String uid = FirebaseAuth.instance.currentUser?.uid ?? "";
    if (code.isEmpty) return;
    try {
      final query = await FirebaseFirestore.instance
          .collection('groups')
          .where('code', isEqualTo: code)
          .get();
      if (query.docs.isNotEmpty) {
        await query.docs.first.reference.update({
          'members': FieldValue.arrayUnion([uid])
        });
        if (!mounted) return;
        Navigator.popUntil(context, (route) => route.isFirst); 
      } else {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("ไม่พบรหัสกลุ่มนี้")));
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Error: $e")));
    }
  }
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Join Group")),
      body: Padding(
          padding: const EdgeInsets.all(30),
          child: Column(children: [
            TextField(
                controller: _codeController,
                decoration: InputDecoration(
                    hintText: "Group Code",
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(20)))),
            const SizedBox(height: 30),
            ElevatedButton(onPressed: _join, child: const Text("JOIN"))
          ])),
    );
  }
}

class CreateGroupPage extends StatefulWidget {
  const CreateGroupPage({super.key});
  @override
  State<CreateGroupPage> createState() => _CreateGroupPageState();
}

class _CreateGroupPageState extends State<CreateGroupPage> {
  final _nameCtrl = TextEditingController();
  File? _groupImage; // ✅ ตัวแปรเก็บไฟล์รูป
  bool _isCreating = false;

  // ฟังก์ชันเลือกรูป
  Future<void> _pickImage() async {
    final pickedFile = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (pickedFile != null) {
      setState(() => _groupImage = File(pickedFile.path));
    }
  }

  // ฟังก์ชันอัปโหลด (แนะนำให้ก๊อปปี้ไปวางรวมกับ Helper ของคุณ)
  Future<String?> _uploadToCloudinary(File file) async {
    try {
      final url = Uri.parse('https://api.cloudinary.com/v1_1/dh4lk2lo5/image/upload');
      final request = http.MultipartRequest('POST', url)
        ..fields['upload_preset'] = 'geonote_preset'
        ..files.add(await http.MultipartFile.fromPath('file', file.path));
      final response = await request.send();
      if (response.statusCode == 200) {
        final data = jsonDecode(await response.stream.bytesToString());
        return data['secure_url'];
      }
    } catch (e) { print(e); }
    return null;
  }

  Future<void> _createGroup() async {
    final user = FirebaseAuth.instance.currentUser; // เก็บตัวแปร user ไว้ใช้
    if (_nameCtrl.text.trim().isEmpty || user == null) return;
    
    setState(() => _isCreating = true);

    String? imageUrl;
    if (_groupImage != null) {
      imageUrl = await _uploadToCloudinary(_groupImage!);
    }

    // สุ่มรหัสกลุ่ม 6 หลัก
    String code = Random().nextInt(999999).toString().padLeft(6, '0');

    try {
      await FirebaseFirestore.instance.collection('groups').add({
        'name': _nameCtrl.text.trim(),
        'code': code,
        'groupImage': imageUrl ?? "", 
        'members': [user.uid],         // เพิ่มคนสร้างเข้าเป็นสมาชิกคนแรก
        'createdBy': user.uid,         // ข้อมูลเดิมที่มีอยู่
        
        // ✅ เพิ่มฟิลด์ใหม่ตามที่วางแผนไว้
        'ownerId': user.uid,           // กำหนดให้คนสร้างเป็น Owner
        'assistants': [],              // เริ่มต้นเป็นลิสต์ว่าง (ยังไม่มีผู้ช่วย)
        
        'createdAt': FieldValue.serverTimestamp(), // แนะนำให้เก็บเวลาสร้างไว้ด้วยครับ
      });

      if (mounted) {
        Navigator.pop(context); // ออกจากหน้า Create
        Navigator.pop(context); // ออกจากหน้า Add กลับไปหน้า List
      }
    } catch (e) {
      print("Create Group Error: $e");
      if (mounted) {
        setState(() => _isCreating = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("สร้างกลุ่มไม่สำเร็จ กรุณาลองใหม่")),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Create Group")),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(30),
        child: Column(children: [
          GestureDetector(
            onTap: _pickImage,
            child: CircleAvatar(
              radius: 60,
              backgroundImage: _groupImage != null ? FileImage(_groupImage!) : null,
              child: _groupImage == null ? const Icon(Icons.camera_alt, size: 40) : null,
            ),
          ),
          const SizedBox(height: 20),
          TextField(controller: _nameCtrl, decoration: const InputDecoration(labelText: "Group Name")),
          const SizedBox(height: 30),
          _isCreating 
            ? const CircularProgressIndicator()
            : ElevatedButton(onPressed: _createGroup, child: const Text("Confirm and Create")),
        ]),
      ),
    );
  }
}

// --- หน้าแสดงแผนที่ (อัปเดตระบบ Location + Fixed Camera + Rotate Phone) ---
class MapPage extends StatefulWidget {
  final String groupName;
  final String groupId;
  const MapPage({super.key, required this.groupName, required this.groupId});

  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> {
  // ☁️ [CLOUDINARY SETTINGS]
  final String cloudName = "dh4lk2lo5";
  final String uploadPreset = "geonote_preset";
  bool _isFirstLocationUpdate = true;

  final MapController _mapController = MapController();
  LatLng _currentLatLng = const LatLng(13.7563, 100.5018);
  double _currentHeading = 0.0;
  StreamSubscription<Position>? _positionStream;
  
  // ✅ เพิ่ม Timer สำหรับการ Refresh หน้าจอทุกนาทีเพื่อให้เวลา Event อัปเดตสดๆ
  StreamSubscription? _timerSubscription;

  File? _selectedImage;
  final ImagePicker _picker = ImagePicker();
  bool _isUploading = false;

  @override
  void initState() {
    super.initState();
    _initLocationTracking();
    
    // ✅ ตั้งค่าให้ UI อัปเดตทุก 1 นาที เพื่อเช็คการปรากฏ/หายไปของ Event โดยไม่ต้องเปลี่ยนหน้า
    _timerSubscription = Stream.periodic(const Duration(minutes: 1)).listen((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
  // ✅ ยกเลิก Stream ก่อนล้าง Controller
  _positionStream?.cancel();
  _timerSubscription?.cancel();
  // บางครั้ง .dispose() ของ MapController อาจทำให้เกิดปัญหาถ้าถูกเรียกซ้ำ 
  // หากยังหลุดอยู่ ให้ลองคอมเมนต์บรรทัดข้างล่างนี้ดูครับ
  // _mapController.dispose(); 
  super.dispose();
}

  void _initLocationTracking() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return;

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return;
    }

    _positionStream = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 1, // ขยับ 1 เมตรให้อัปเดต
      ),
    ).listen((Position position) {
      if (mounted) {
        LatLng newLatLng = LatLng(position.latitude, position.longitude);
        setState(() {
          _currentLatLng = newLatLng;
          _currentHeading = position.heading;
        });

        // ✅ ถ้าเป็นการจับพิกัดได้ครั้งแรก ให้เลื่อนแผนที่ไปหาทันที
        if (_isFirstLocationUpdate) {
          // ใช้ความสูงของหน้าจอหรือเช็คว่า Controller พร้อมใช้งานหรือยัง
          Future.delayed(const Duration(milliseconds: 500), () {
            if (mounted) {
              _mapController.move(newLatLng, 16.0);
              _isFirstLocationUpdate = false;
            }
          });
        }
      }
    });
  }

  String _getTimeAgo(Timestamp? timestamp) {
    if (timestamp == null) return "เมื่อนานมาแล้ว";
    final diff = DateTime.now().difference(timestamp.toDate());
    if (diff.inMinutes < 1) return "เมื่อสักครู่";
    if (diff.inMinutes < 60) return "${diff.inMinutes} นาทีที่แล้ว";
    if (diff.inHours < 24) return "${diff.inHours} ชั่วโมงที่แล้ว";
    return "${diff.inDays} วันที่แล้ว";
  }

  Future<String> _uploadImage(File image) async {
    try {
      var request = http.MultipartRequest(
        'POST',
        Uri.parse('https://api.cloudinary.com/v1_1/$cloudName/image/upload'),
      );
      request.fields['upload_preset'] = uploadPreset;
      request.files.add(await http.MultipartFile.fromPath('file', image.path));

      var response = await request.send();
      if (response.statusCode == 200) {
        var responseData = await response.stream.toBytes();
        var responseString = String.fromCharCodes(responseData);
        var jsonResponse = jsonDecode(responseString);
        return jsonResponse['secure_url'];
      }
      return "";
    } catch (e) {
      return "";
    }
  }

  Future<DateTime?> _pickDateTime() async {
    DateTime? date = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime.now(),
      lastDate: DateTime(2100),
    );
    if (date == null) return null;
    TimeOfDay? time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
    );
    if (time == null) return null;
    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }

  // ✅ ฟังก์ชันแก้ไขโน้ต (เพิ่มการแก้ไขเวลา Event)
  void _showEditNoteDialog(Map<String, dynamic> note, String noteId, bool isManagement) {
    final titleCtrl = TextEditingController(text: note['title']);
    final descCtrl = TextEditingController(text: note['description'] ?? note['content']);
    
    DateTime? vAt = (note['visibleAt'] as Timestamp?)?.toDate();
    DateTime? eAt = (note['expireAt'] as Timestamp?)?.toDate();
    String type = note['type'] ?? "general";

    File? editImage;
    String currentImageUrl = note['imageUrl'] ?? "";
    bool isUpdating = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => Container(
          decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
          padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom, left: 25, right: 25, top: 15),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text("แก้ไขหมุด", style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                const SizedBox(height: 20),
                
                // --- ส่วนเลือกรูปภาพ ---
                GestureDetector(
                  onTap: () async {
                    final XFile? image = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 50);
                    if (image != null) setModalState(() => editImage = File(image.path));
                  },
                  child: Container(
                    height: 180, width: double.infinity,
                    decoration: BoxDecoration(color: Colors.grey[200], borderRadius: BorderRadius.circular(20)),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          if (editImage != null)
                            Image.file(editImage!, fit: BoxFit.cover, width: double.infinity, height: double.infinity)
                          else if (currentImageUrl.isNotEmpty)
                            Image.network(currentImageUrl, fit: BoxFit.cover, width: double.infinity, height: double.infinity)
                          else
                            const Icon(Icons.add_a_photo, size: 50, color: Colors.grey),
                          Container(
                            color: Colors.black.withOpacity(0.1),
                            alignment: Alignment.bottomRight,
                            padding: const EdgeInsets.all(10),
                            child: const CircleAvatar(backgroundColor: Colors.blueAccent, radius: 18, child: Icon(Icons.camera_alt, size: 18, color: Colors.white)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // ✅ เพิ่มปุ่มแก้ไขเวลา (เฉพาะ Event)
                if (type == "event" && isManagement) ...[
                  ListTile(
                    leading: const Icon(Icons.calendar_month, color: Colors.purple),
                    title: Text(vAt == null ? "ตั้งเวลาเริ่มแสดง" : "เริ่ม: ${vAt.toString().substring(0, 16)}"),
                    onTap: () async { var d = await _pickDateTime(); if (d != null) setModalState(() => vAt = d); },
                  ),
                  ListTile(
                    leading: const Icon(Icons.timer_off, color: Colors.redAccent),
                    title: Text(eAt == null ? "ตั้งเวลาลบอัตโนมัติ" : "ลบ: ${eAt.toString().substring(0, 16)}"),
                    onTap: () async { var d = await _pickDateTime(); if (d != null) setModalState(() => eAt = d); },
                  ),
                  const Divider(),
                ],

                TextField(controller: titleCtrl, decoration: InputDecoration(labelText: "หัวข้อ", filled: true, fillColor: Colors.grey[100], border: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide.none))),
                const SizedBox(height: 15),
                TextField(controller: descCtrl, maxLines: 3, decoration: InputDecoration(labelText: "รายละเอียด", filled: true, fillColor: Colors.grey[100], border: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide.none))),
                const SizedBox(height: 25),
                SizedBox(
                  width: double.infinity, height: 60,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: Colors.blueAccent, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15))),
                    onPressed: isUpdating ? null : () async {
                      setModalState(() => isUpdating = true);
                      String finalImageUrl = currentImageUrl;
                      if (editImage != null) finalImageUrl = await _uploadImage(editImage!);

                      await FirebaseFirestore.instance.collection('groups').doc(widget.groupId).collection('notes').doc(noteId).update({
                        'title': titleCtrl.text,
                        'description': descCtrl.text,
                        'imageUrl': finalImageUrl,
                        'visibleAt': vAt != null ? Timestamp.fromDate(vAt!) : null,
                        'expireAt': eAt != null ? Timestamp.fromDate(eAt!) : null,
                        'isEdited': true,
                        'lastUpdatedAt': FieldValue.serverTimestamp(),
                      });
                      if (mounted) Navigator.pop(context);
                    },
                    child: isUpdating ? const CircularProgressIndicator(color: Colors.white) : const Text("บันทึกการแก้ไข", style: TextStyle(color: Colors.white, fontSize: 16)),
                  ),
                ),
                const SizedBox(height: 30),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ✅ ฟังก์ชันแสดงรายละเอียด (เพิ่มการแจ้งเตือนเวลาลบ)
  void _showNoteDetail(Map<String, dynamic> note, String noteId) async {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) return;

    final groupSnap = await FirebaseFirestore.instance.collection('groups').doc(widget.groupId).get();
    if (!groupSnap.exists) return;
    final groupData = groupSnap.data() as Map<String, dynamic>;

    final String ownerId = groupData['ownerId'] ?? "";
    final List assistants = groupData['assistants'] ?? [];
    final bool isOwner = currentUser.uid == ownerId;
    final bool isAssistant = assistants.contains(currentUser.uid);
    final bool isNoteCreator = currentUser.uid == (note['userId'] ?? "");

    final String type = note['type'] ?? "general";
    final DateTime? expireAt = (note['expireAt'] as Timestamp?)?.toDate();
    
    bool canEdit = false;
    bool canDelete = isOwner || isAssistant || isNoteCreator;

    if (type == "general") {
      canEdit = isNoteCreator;
    } else {
      canEdit = isOwner || isAssistant;
    }

    bool showCreator = true;
    if (type == "event" && !(isOwner || isAssistant)) showCreator = false;

    if (!mounted) return;

    // ✅ แก้ไขเฉพาะส่วน showModalBottomSheet ในฟังก์ชัน _showNoteDetail
    showModalBottomSheet(
      context: context,
      isScrollControlled: true, // อนุญาตให้ยืดได้ตามความเหมาะสม
      backgroundColor: Colors.transparent,
      builder: (context) {
        return Container(
          // กำหนดความสูงสูงสุดไม่ให้เกิน 80% ของหน้าจอ เพื่อความสวยงาม
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.8,
          ),
          decoration: const BoxDecoration(
            color: Colors.white, 
            borderRadius: BorderRadius.vertical(top: Radius.circular(25))
          ),
          padding: const EdgeInsets.fromLTRB(20, 15, 20, 30),
          child: Column(
            mainAxisSize: MainAxisSize.min, // ให้ Column ใช้พื้นที่เท่าที่จำเป็น
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // แถบเส้นเทาๆ ด้านบนสำหรับดึงปิด
              Center(child: Container(width: 40, height: 4, margin: const EdgeInsets.only(bottom: 15), decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(10)))),
              
              // ส่วนหัว (User Info + Edit/Delete) ไม่ต้องเลื่อนไปพร้อมข้อความ
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  if (showCreator)
                    Expanded(
                      child: FutureBuilder<DocumentSnapshot>(
                        future: FirebaseFirestore.instance.collection('users').doc(note['userId']).get(),
                        builder: (context, userSnap) {
                          String name = note['createdBy'] ?? "Unknown";
                          String? pImg;
                          if (userSnap.hasData && userSnap.data!.exists) {
                            var d = userSnap.data!.data() as Map<String, dynamic>;
                            name = d['username'] ?? name;
                            pImg = d['profileImage'];
                          }
                          return Row(
                            children: [
                              CircleAvatar(radius: 20, backgroundImage: (pImg != null) ? NetworkImage(pImg) : null, child: (pImg == null) ? const Icon(Icons.person) : null),
                              const SizedBox(width: 10),
                              Flexible(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(name, style: const TextStyle(fontWeight: FontWeight.bold), overflow: TextOverflow.ellipsis),
                                Text(_getTimeAgo(note['createdAt'] as Timestamp?), style: const TextStyle(fontSize: 11, color: Colors.grey)),
                              ])),
                            ],
                          );
                        },
                      ),
                    )
                  else
                    const Text("อีเวนต์ของกลุ่ม", style: TextStyle(color: Colors.purple, fontWeight: FontWeight.bold)),
                  Row(
                    children: [
                      if (canEdit) IconButton(onPressed: () { Navigator.pop(context); _showEditNoteDialog(note, noteId, isOwner || isAssistant); }, icon: const Icon(Icons.edit_note, color: Colors.blue)),
                      if (canDelete) IconButton(onPressed: () { Navigator.pop(context); _confirmDelete(noteId); }, icon: const Icon(Icons.delete_outline, color: Colors.red)),
                    ],
                  )
                ],
              ),

              // ✅ ส่วนเนื้อหาที่ต้องทำให้เลื่อนได้ (Scrollable Content)
              Flexible( // ใช้ Flexible เพื่อให้ส่วนนี้ยืดหดได้ในพื้นที่ที่เหลือ
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // แจ้งเตือนเวลาลบอัตโนมัติ
                      if (type == "event" && expireAt != null)
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(top: 15),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(color: Colors.red[50], borderRadius: BorderRadius.circular(12)),
                          child: Row(
                            children: [
                              const Icon(Icons.auto_delete, color: Colors.redAccent, size: 20),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  "หมุดนี้จะถูกลบอัตโนมัติใน: ${expireAt.day}/${expireAt.month} ${expireAt.hour}:${expireAt.minute.toString().padLeft(2, '0')}",
                                  style: const TextStyle(color: Colors.redAccent, fontSize: 12, fontWeight: FontWeight.bold),
                                ),
                              ),
                            ],
                          ),
                        ),

                      const SizedBox(height: 15),
                      if (type != "general") 
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(color: type == "event" ? Colors.purple[50] : Colors.orange[50], borderRadius: BorderRadius.circular(8)),
                          child: Text(type.toUpperCase(), style: TextStyle(color: type == "event" ? Colors.purple : Colors.orange, fontSize: 10, fontWeight: FontWeight.bold)),
                        ),
                      
                      const SizedBox(height: 10),
                      Text(note['title'] ?? "", style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                      
                      const SizedBox(height: 8),
                      // ✅ ข้อความรายละเอียดที่ยาวมากๆ จะเลื่อนอ่านได้ที่นี่
                      Text(
                        note['description'] ?? "", 
                        style: const TextStyle(fontSize: 16, height: 1.5), // เพิ่ม height เพื่อให้อ่านง่ายขึ้น
                      ),
                      
                      if (note['imageUrl'] != null && note['imageUrl'].toString().isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 15), 
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(15), 
                            child: Image.network(
                              note['imageUrl'], 
                              width: double.infinity, 
                              fit: BoxFit.contain
                            )
                          )
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      }
    );
  }

  void _confirmDelete(String noteId) {
    showDialog(context: context, builder: (ctx) => AlertDialog(
      title: const Text("ลบหมุดนี้?"),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("ยกเลิก")),
        ElevatedButton(onPressed: () async {
          await FirebaseFirestore.instance.collection('groups').doc(widget.groupId).collection('notes').doc(noteId).delete();
          if (mounted) Navigator.pop(ctx);
        }, child: const Text("ลบ")),
      ],
    ));
  }

  void _showAddNoteDialog() async {
    final currentUser = FirebaseAuth.instance.currentUser;
    final groupSnap = await FirebaseFirestore.instance.collection('groups').doc(widget.groupId).get();
    final groupData = groupSnap.data() as Map<String, dynamic>;
    final bool isManagement = (groupData['ownerId'] == currentUser?.uid) || (groupData['assistants'] as List).contains(currentUser?.uid);

    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    String selectedType = "general";
    DateTime? vAt;
    DateTime? eAt;
    _selectedImage = null;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => Container(
          decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
          padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom, left: 25, right: 25, top: 15),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text("บันทึกหมุดใหม่", style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                const SizedBox(height: 15),
                if (isManagement)
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'general', label: Text('ทั่วไป'), icon: Icon(Icons.pin_drop)),
                      ButtonSegment(value: 'event', label: Text('อีเวนต์'), icon: Icon(Icons.event)),
                      ButtonSegment(value: 'history', label: Text('ประวัติ'), icon: Icon(Icons.history)),
                    ],
                    selected: {selectedType},
                    onSelectionChanged: (set) => setModalState(() => selectedType = set.first),
                  ),
                const SizedBox(height: 15),
                if (selectedType == "event") ...[
                  ListTile(
                    title: Text(vAt == null ? "ตั้งเวลาเริ่มแสดง" : "เริ่ม: ${vAt.toString().substring(0, 16)}"),
                    trailing: const Icon(Icons.calendar_today),
                    onTap: () async { var d = await _pickDateTime(); if (d != null) setModalState(() => vAt = d); },
                  ),
                  ListTile(
                    title: Text(eAt == null ? "ตั้งเวลาลบอัตโนมัติ" : "ลบ: ${eAt.toString().substring(0, 16)}"),
                    trailing: const Icon(Icons.timer_off),
                    onTap: () async { var d = await _pickDateTime(); if (d != null) setModalState(() => eAt = d); },
                  ),
                ],
                GestureDetector(
                  onTap: () async {
                    final XFile? image = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 50);
                    if (image != null) setModalState(() => _selectedImage = File(image.path));
                  },
                  child: Container(
                    height: 150, width: double.infinity,
                    decoration: BoxDecoration(color: Colors.blue[50], borderRadius: BorderRadius.circular(20)),
                    child: _selectedImage == null ? const Icon(Icons.add_a_photo, size: 40, color: Colors.blue) : ClipRRect(borderRadius: BorderRadius.circular(20), child: Image.file(_selectedImage!, fit: BoxFit.cover)),
                  ),
                ),
                const SizedBox(height: 15),
                TextField(controller: titleCtrl, decoration: InputDecoration(hintText: "หัวข้อ...", filled: true, fillColor: Colors.grey[100], border: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide.none))),
                const SizedBox(height: 10),
                TextField(controller: descCtrl, maxLines: 2, decoration: InputDecoration(hintText: "รายละเอียด...", filled: true, fillColor: Colors.grey[100], border: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide.none))),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity, height: 55,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: Colors.blueAccent, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15))),
                    onPressed: _isUploading ? null : () async {
                      if (titleCtrl.text.isEmpty) return;
                      setModalState(() => _isUploading = true);
                      String url = "";
                      if (_selectedImage != null) url = await _uploadImage(_selectedImage!);
                      await FirebaseFirestore.instance.collection('groups').doc(widget.groupId).collection('notes').add({
                        'title': titleCtrl.text,
                        'description': descCtrl.text,
                        'latitude': _currentLatLng.latitude,
                        'longitude': _currentLatLng.longitude,
                        'imageUrl': url,
                        'type': selectedType,
                        'visibleAt': vAt != null ? Timestamp.fromDate(vAt!) : null,
                        'expireAt': eAt != null ? Timestamp.fromDate(eAt!) : null,
                        'userId': currentUser?.uid,
                        'createdBy': currentUser?.displayName ?? "User",
                        'createdAt': FieldValue.serverTimestamp(),
                      });
                      if (mounted) { setModalState(() => _isUploading = false); Navigator.pop(context); }
                    },
                    child: _isUploading ? const CircularProgressIndicator(color: Colors.white) : const Text("ปักหมุด", style: TextStyle(color: Colors.white)),
                  ),
                ),
                const SizedBox(height: 30),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final String currentUserId = FirebaseAuth.instance.currentUser?.uid ?? "";

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.groupName), 
        actions: [
          IconButton(
            icon: const Icon(Icons.settings), 
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (context) => GroupMenuPage(groupName: widget.groupName, groupId: widget.groupId)))
          ),
        ]
      ),
      body: Stack( // ✅ ใช้ Stack เพื่อวางปุ่มทับบนแผนที่
        children: [
          FutureBuilder<DocumentSnapshot>(
            future: FirebaseFirestore.instance.collection('groups').doc(widget.groupId).get(),
            builder: (context, groupSnap) {
              if (!groupSnap.hasData) return const Center(child: CircularProgressIndicator());
              final gData = groupSnap.data!.data() as Map<String, dynamic>;
              final bool isManagement = (gData['ownerId'] == currentUserId) || (gData['assistants'] as List).contains(currentUserId);

              return StreamBuilder<QuerySnapshot>(
                stream: FirebaseFirestore.instance.collection('groups').doc(widget.groupId).collection('notes').snapshots(),
                builder: (context, snapshot) {
                  List<Marker> markers = [];
                  
                  // หมุดตำแหน่งปัจจุบัน (ลูกศร)
                  markers.add(Marker(
                    point: _currentLatLng, 
                    width: 40, 
                    height: 40, 
                    child: Transform.rotate(
                      angle: (_currentHeading * (pi / 180)), 
                      child: const Icon(Icons.navigation, color: Colors.blue, size: 25)
                    )
                  ));
                  
                  if (snapshot.hasData) {
                    final now = DateTime.now();
                    for (var doc in snapshot.data!.docs) {
                      var data = doc.data() as Map<String, dynamic>;
                      String type = data['type'] ?? "general";
                      DateTime? vAt = (data['visibleAt'] as Timestamp?)?.toDate();
                      DateTime? eAt = (data['expireAt'] as Timestamp?)?.toDate();
                      
                      bool shouldShow = true;
                      double opacity = 1.0;

                      if (type == "event") {
                        if (eAt != null && now.isAfter(eAt)) shouldShow = false;
                        if (vAt != null && now.isBefore(vAt)) {
                          if (isManagement) opacity = 0.4; else shouldShow = false;
                        }
                      }

                      if (shouldShow) {
                        markers.add(Marker(
                          point: LatLng(data['latitude'], data['longitude']),
                          width: 45, height: 45,
                          child: Opacity(
                            opacity: opacity,
                            child: GestureDetector(
                              onTap: () => _showNoteDetail(data, doc.id),
                              child: Icon(
                                type == "event" ? Icons.stars : (type == "history" ? Icons.history_edu : Icons.location_on),
                                color: type == "event" ? Colors.purple : (type == "history" ? Colors.orange : Colors.red),
                                size: 40,
                              ),
                            ),
                          ),
                        ));
                      }
                    }
                  }
                  return FlutterMap(
                    mapController: _mapController,
                    options: MapOptions(
                      initialCenter: _currentLatLng, 
                      initialZoom: 16.0,
                    ),
                    children: [
                      TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', userAgentPackageName: 'com.example.geonote'),
                      MarkerLayer(markers: markers),
                    ],
                  );
                },
              );
            }
          ),

          // 📍 ปุ่มเลื่อนหาตัวเอง (ซ้ายล่าง)
          Positioned(
            left: 20,
            bottom: 20,
            child: FloatingActionButton(
              heroTag: "btn_mylocation", // กัน Error ถ้ามี FAB หลายตัว
              mini: true, 
              backgroundColor: Colors.white,
              elevation: 4,
              onPressed: () {
                _mapController.move(_currentLatLng, 16.0);
              },
              child: const Icon(Icons.my_location, color: Colors.blueAccent),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddNoteDialog, 
        backgroundColor: Colors.blueAccent, 
        icon: const Icon(Icons.add_location_alt, color: Colors.white), 
        label: const Text("ปักหมุดที่นี่", style: TextStyle(color: Colors.white))
      ),
    );
  }
}

class GroupMenuPage extends StatefulWidget {
  final String groupName;
  final String groupId;
  const GroupMenuPage({super.key, required this.groupName, required this.groupId});
  @override
  State<GroupMenuPage> createState() => _GroupMenuPageState();
}

class _GroupMenuPageState extends State<GroupMenuPage> {
  final String _currentUid = FirebaseAuth.instance.currentUser?.uid ?? "";

  // ✅ ดึงข้อมูล User
  Future<Map<String, dynamic>> _fetchMemberInfo(String uid) async {
    try {
      var doc = await FirebaseFirestore.instance.collection('users').doc(uid).get();
      if (doc.exists) {
        return {
          'username': doc.data()?['username'] ?? "Unknown User",
          'profileImage': doc.data()?['profileImage'] ?? "",
        };
      }
    } catch (e) {
      debugPrint("Error fetching user $uid: $e");
    }
    return {'username': "User: ${uid.substring(0, 5)}", 'profileImage': ""};
  }

  // ✅ ฟังก์ชันเตะสมาชิกออก
  Future<void> _kickMember(String targetUid) async {
    try {
      await FirebaseFirestore.instance.collection('groups').doc(widget.groupId).update({
        'members': FieldValue.arrayRemove([targetUid]),
        'assistants': FieldValue.arrayRemove([targetUid]), // ถ้าเป็นผู้ช่วยก็ให้หลุดด้วย
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("นำสมาชิกออกจากกลุ่มแล้ว")));
    } catch (e) {
      debugPrint("Kick Error: $e");
    }
  }

  // ✅ ฟังก์ชันแต่งตั้งผู้ช่วย (เฉพาะ Owner)
  Future<void> _toggleAssistant(String targetUid, bool isCurrentlyAssistant) async {
    try {
      await FirebaseFirestore.instance.collection('groups').doc(widget.groupId).update({
        'assistants': isCurrentlyAssistant 
            ? FieldValue.arrayRemove([targetUid]) 
            : FieldValue.arrayUnion([targetUid]),
      });
      String msg = isCurrentlyAssistant ? "ยกเลิกตำแหน่งผู้ช่วยแล้ว" : "แต่งตั้งเป็นผู้ช่วยเรียบร้อย";
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } catch (e) {
      debugPrint("Assistant Update Error: $e");
    }
  }

  // ✅ ฟังก์ชันออกจากกลุ่มเอง
  Future<void> _leaveGroup() async {
    try {
      await FirebaseFirestore.instance.collection('groups').doc(widget.groupId).update({
        'members': FieldValue.arrayRemove([_currentUid]),
        'assistants': FieldValue.arrayRemove([_currentUid]),
      });
      if (!mounted) return;
      Navigator.popUntil(context, (route) => route.isFirst);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("ออกจากกลุ่มเรียบร้อยแล้ว")));
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("ไม่สามารถออกจากกลุ่มได้: $e")));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: Colors.black,
        actions: [
          PopupMenuButton<String>(
            onSelected: (value) { if (value == 'leave') _showLeaveConfirm(); },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'leave',
                child: Row(children: [Icon(Icons.exit_to_app, color: Colors.red), SizedBox(width: 10), Text("Leave Group", style: TextStyle(color: Colors.red))]),
              ),
            ],
          ),
        ],
      ),
      body: StreamBuilder<DocumentSnapshot>(
        stream: FirebaseFirestore.instance.collection('groups').doc(widget.groupId).snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData || !snapshot.data!.exists) return const Center(child: CircularProgressIndicator());
          
          var groupData = snapshot.data!.data() as Map<String, dynamic>;
          String currentGroupName = groupData['name'] ?? widget.groupName;
          String? groupImg = groupData['groupImage'];
          List members = groupData['members'] ?? [];
          List assistants = groupData['assistants'] ?? [];
          String ownerId = groupData['ownerId'] ?? "";

          // เช็คสิทธิ์ของเราเอง
          bool iAmOwner = _currentUid == ownerId;
          bool iAmAssistant = assistants.contains(_currentUid);
          bool iCanManage = iAmOwner || iAmAssistant;

          return Column(children: [
            CircleAvatar(
              radius: 50,
              backgroundColor: Colors.grey[200],
              backgroundImage: (groupImg != null && groupImg.isNotEmpty) ? NetworkImage(groupImg) : null,
              child: (groupImg == null || groupImg.isEmpty) ? const Icon(Icons.group, size: 40) : null,
            ),
            const SizedBox(height: 10),
            Text(currentGroupName, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
            
            // ให้เฉพาะ Owner หรือ Assistant แก้ไขกลุ่มได้ (หรือตามใจชอบ)
            if (iCanManage)
              TextButton(
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (context) => GroupEditPage(groupName: currentGroupName, groupId: widget.groupId))),
                child: const Text("Edit Group")
              ),
            const Divider(),
            const ListTile(leading: Icon(Icons.people), title: Text("Members", style: TextStyle(fontWeight: FontWeight.bold))),
            
            Expanded(
              child: ListView.builder(
                itemCount: members.length,
                itemBuilder: (context, index) {
                  String memberUid = members[index].toString();
                  bool isTargetOwner = memberUid == ownerId;
                  bool isTargetAssistant = assistants.contains(memberUid);
                  bool isMe = memberUid == _currentUid;

                  return FutureBuilder<Map<String, dynamic>>(
                    future: _fetchMemberInfo(memberUid),
                    builder: (context, userSnapshot) {
                      String name = userSnapshot.data?['username'] ?? "Loading...";
                      String? pImg = userSnapshot.data?['profileImage'];
                      
                      // กำหนดป้ายสถานะ (Subtitle)
                      String roleText = "Member";
                      if (isTargetOwner) roleText = "Owner";
                      else if (isTargetAssistant) roleText = "Assistant";

                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: Colors.blue[50],
                          backgroundImage: (pImg != null && pImg.isNotEmpty) ? NetworkImage(pImg) : null,
                          child: (pImg == null || pImg.isEmpty) ? const Icon(Icons.person) : null,
                        ),
                        title: Text(isMe ? "$name (You)" : name),
                        subtitle: Text(roleText, style: TextStyle(color: isTargetOwner ? Colors.amber[800] : (isTargetAssistant ? Colors.blue : Colors.grey))),
                        
                        // ✅ ส่วนจัดการสมาชิก (3 จุด)
                        trailing: (iCanManage && !isTargetOwner && !isMe) ? PopupMenuButton<String>(
                          onSelected: (val) {
                            if (val == 'kick') _kickMember(memberUid);
                            if (val == 'assistant') _toggleAssistant(memberUid, isTargetAssistant);
                          },
                          itemBuilder: (context) => [
                            // Owner และ Assistant เห็นเมนูเตะสมาชิก
                            const PopupMenuItem(value: 'kick', child: Text("เตะออกจากกลุ่ม", style: TextStyle(color: Colors.red))),
                            
                            // ✅ เฉพาะ Owner เท่านั้นที่เห็นเมนูแต่งตั้งผู้ช่วย
                            if (iAmOwner)
                              PopupMenuItem(
                                value: 'assistant', 
                                child: Text(isTargetAssistant ? "ปลดจากการเป็นผู้ช่วย" : "แต่งตั้งเป็นผู้ช่วย")
                              ),
                          ],
                        ) : null,
                      );
                    },
                  );
                },
              ),
            ),
          ]);
        }
      ),
    );
  }

  void _showLeaveConfirm() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Leave Group"),
        content: const Text("คุณแน่ใจหรือไม่ว่าต้องการออกจากกลุ่มนี้?"),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text("ยกเลิก")),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _leaveGroup();
            },
            child: const Text("ออกจากกลุ่ม", style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }
}

// --- หน้าแก้ไขกลุ่ม ---
// ✅ แก้ไขส่วนหัวของคลาส GroupEditPage ให้รับทั้ง ID และ Name
class GroupEditPage extends StatefulWidget {
  final String groupId;
  final String groupName; // ✅ เพิ่มเพื่อให้รับชื่อกลุ่มได้

  const GroupEditPage({
    super.key, 
    required this.groupId, 
    required this.groupName, // ✅ เพิ่มใน Constructor
  });

  @override
  State<GroupEditPage> createState() => _GroupEditPageState();
}

class _GroupEditPageState extends State<GroupEditPage> {
  final _firestore = FirebaseFirestore.instance;
  final _nameCtrl = TextEditingController();
  String? groupCode;
  
  // ✅ ตัวแปรสำหรับระบบรูปภาพกลุ่ม
  File? _newImage;
  String? _currentImageUrl;
  bool _isUpdating = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl.text = widget.groupName; // ใช้ชื่อที่ส่งมาจากหน้า Map ก่อน
    _loadGroupData();
  }

  // โหลดข้อมูลล่าสุดจาก Firebase
  Future<void> _loadGroupData() async {
    var doc = await _firestore.collection('groups').doc(widget.groupId).get();
    if (doc.exists) {
      Map<String, dynamic> data = doc.data() as Map<String, dynamic>;
      setState(() {
        _nameCtrl.text = data['name'] ?? widget.groupName;
        groupCode = data['code'] ?? ""; 
        _currentImageUrl = data['groupImage']; // ดึง URL รูปกลุ่ม
      });
    }
  }

  // ✅ ฟังก์ชันอัปโหลดรูปไป Cloudinary (ใส่ค่าของคุณด้วยนะครับ)
  Future<String?> _uploadToCloudinary(File file) async {
    try {
      final url = Uri.parse('https://api.cloudinary.com/v1_1/dh4lk2lo5/image/upload');
      final request = http.MultipartRequest('POST', url)
        ..fields['upload_preset'] = 'geonote_preset'
        ..files.add(await http.MultipartFile.fromPath('file', file.path));
      
      final response = await request.send();
      if (response.statusCode == 200) {
        final resData = jsonDecode(await response.stream.bytesToString());
        return resData['secure_url'];
      }
    } catch (e) {
      debugPrint("Upload Error: $e");
    }
    return null;
  }

  Future<void> _update() async {
    setState(() => _isUpdating = true);
    try {
      String? imageUrl = _currentImageUrl;

      // ถ้ามีการเลือกรูปใหม่ ให้อัปโหลดก่อนบันทึก
      if (_newImage != null) {
        imageUrl = await _uploadToCloudinary(_newImage!);
      }

      await _firestore.collection('groups').doc(widget.groupId).update({
        'name': _nameCtrl.text.trim(),
        'groupImage': imageUrl, // บันทึก URL รูปกลุ่มลง Firestore
      });

      if (mounted) Navigator.pop(context);
    } catch (e) {
      debugPrint("Update Error: $e");
    } finally {
      if (mounted) setState(() => _isUpdating = false);
    }
    
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        centerTitle: true,
        leading: TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text("Cancel", style: TextStyle(color: Colors.red, fontSize: 16)),
        ),
        title: const Text("Edit Group", style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
        actions: [
          _isUpdating 
            ? const Center(child: Padding(padding: EdgeInsets.all(10), child: CircularProgressIndicator(strokeWidth: 2)))
            : TextButton(
                onPressed: _update,
                child: const Text("Confirm", style: TextStyle(color: Colors.blue, fontSize: 16, fontWeight: FontWeight.bold)),
              )
        ],
        backgroundColor: Colors.white,
        elevation: 0.5,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(30),
        child: Column(children: [
          // ✅ ส่วนเลือกรูปกลุ่ม
          GestureDetector(
            onTap: () async {
              final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
              if (picked != null) setState(() => _newImage = File(picked.path));
            },
            child: Stack(
              alignment: Alignment.bottomRight,
              children: [
                CircleAvatar(
                  radius: 60,
                  backgroundColor: Colors.grey[200],
                  backgroundImage: _newImage != null 
                      ? FileImage(_newImage!) 
                      : (_currentImageUrl != null ? NetworkImage(_currentImageUrl!) : null) as ImageProvider?,
                  child: (_newImage == null && _currentImageUrl == null) 
                      ? const Icon(Icons.group, size: 60, color: Colors.grey) : null,
                ),
                const CircleAvatar(
                  backgroundColor: Colors.blueAccent,
                  radius: 18,
                  child: Icon(Icons.camera_alt, size: 18, color: Colors.white),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          const Text("Tap to change group photo", style: TextStyle(color: Colors.grey)),
          const SizedBox(height: 40),
          TextField(
            controller: _nameCtrl, 
            decoration: const InputDecoration(labelText: "Group Name", border: OutlineInputBorder())
          ),
          const SizedBox(height: 20),
          ListTile(
            title: const Text("Group Code"),
            subtitle: Text(groupCode ?? "Loading...",
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.blue)),
          ),
        ]),
      ),
    );
  }
}

class MenuPage extends StatelessWidget {
  const MenuPage({super.key});

  @override
  Widget build(BuildContext context) {

    return Scaffold(
      appBar: AppBar(
        title: const Text("Menu"),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        elevation: 0.5,
      ),
      body: Column(
        children: [
          // ส่วนแสดงข้อมูลโปรไฟล์เบื้องต้น
          const Divider(),
          // ปุ่มไปหน้า Profile เดิมของคุณ
          ListTile(
            leading: const Icon(Icons.person_outline),
            title: const Text("Profile"),
            onTap: () {
              Navigator.push(context, MaterialPageRoute(builder: (context) => const ProfilePage()));
            },
          ),
          ListTile(
            leading: const Icon(Icons.feedback_outlined, color: Color.fromARGB(136, 0, 0, 0)),
            title: const Text("Feedback"),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const FeedbackPage()),
              );
            },
          ),
          // ปุ่ม Logout
          ListTile(
            leading: const Icon(Icons.logout, color: Colors.red),
            title: const Text("Logout", style: TextStyle(color: Colors.red)),
            onTap: () async {
              await FirebaseAuth.instance.signOut();
              Navigator.of(context).popUntil((route) => route.isFirst);
            },
          ),
        ],
      ),
    );
  }
}

class FeedbackPage extends StatefulWidget {
  const FeedbackPage({super.key});

  @override
  State<FeedbackPage> createState() => _FeedbackPageState();
}

class _FeedbackPageState extends State<FeedbackPage> {
  final _feedbackController = TextEditingController();
  bool _isSending = false;

  void _submitFeedback() async {
    if (_feedbackController.text.trim().isEmpty) return;

    setState(() => _isSending = true);

    try {
      final user = FirebaseAuth.instance.currentUser;
      await FirebaseFirestore.instance.collection('feedbacks').add({
        'userId': user?.uid,
        'username': user?.displayName ?? "Anonymous",
        'content': _feedbackController.text.trim(),
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("ขอบคุณสำหรับคำแนะนำครับ!"), backgroundColor: Colors.green),
      );
      Navigator.pop(context);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("เกิดข้อผิดพลาด: $e"), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("เสนอแนะคำแนะนำ")),
      body: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          children: [
            const Text(
              "คุณอยากให้ Geonote พัฒนาอะไรเพิ่ม หรือเจอปัญหาตรงไหน บอกเราได้เลยครับ",
              style: TextStyle(fontSize: 16, color: Colors.grey),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _feedbackController,
              maxLines: 5,
              decoration: InputDecoration(
                hintText: "พิมพ์ข้อความที่นี่...",
                filled: true,
                fillColor: Colors.grey[100],
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blueAccent,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                ),
                onPressed: _isSending ? null : _submitFeedback,
                child: _isSending
                    ? const CircularProgressIndicator(color: Colors.white)
                    : const Text("ส่งความเห็น", style: TextStyle(color: Colors.white)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}