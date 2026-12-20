import 'package:flutter/material.dart';
import 'package:stitchfix/customer/request_form_page.dart';
import 'package:stitchfix/helpers.dart';

// Full details of one service: photo gallery, description, time, price.
class ServiceDetailsPage extends StatelessWidget {
  final String shopId;
  final Map<String, dynamic> shop;
  final String serviceId;
  final Map<String, dynamic> service;

  const ServiceDetailsPage({
    super.key,
    required this.shopId,
    required this.shop,
    required this.serviceId,
    required this.service,
  });

  // A white rounded card used for each block of information.
  Widget infoCard({required Widget child}) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: child,
    );
  }

  Widget iconBubble(IconData icon, MaterialColor color) {
    return Container(
      padding: const EdgeInsets.all(7),
      decoration: BoxDecoration(
        color: color.shade100,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, size: 18, color: color.shade700),
    );
  }

  @override
  Widget build(BuildContext context) {
    final photos = servicePhotos(service);
    final duration = (service["duration"] ?? "").toString();
    final description = (service["description"] ?? "").toString();

    return Scaffold(
      appBar: AppBar(title: const Text("Service Details")),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: ServiceGallery(photos: photos),
            ),
          ),

          // name + price + time
          infoCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  service["name"] ?? "",
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.purple.shade50,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    formatPrice(service["price"]),
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Colors.purple.shade800,
                    ),
                  ),
                ),
                if (duration.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      iconBubble(Icons.schedule, Colors.teal),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text("Estimated completion time: $duration"),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),

          // about
          infoCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    iconBubble(Icons.info_outline, Colors.indigo),
                    const SizedBox(width: 10),
                    const Text(
                      "About this service",
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  description.isEmpty
                      ? "No description provided."
                      : description,
                ),
              ],
            ),
          ),

          // shop
          infoCard(
            child: Column(
              children: [
                Row(
                  children: [
                    iconBubble(Icons.storefront, Colors.purple),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        shop["name"] ?? "",
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    iconBubble(Icons.location_on, Colors.orange),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(shop["address"] ?? shop["city"] ?? ""),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
      // the button stays visible at the bottom, so nothing overlaps it
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.purple.withOpacity(0.12),
              blurRadius: 14,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: SizedBox(
              height: 50,
              child: ElevatedButton.icon(
                icon: const Icon(Icons.send),
                label: const Text("Request this Service"),
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => RequestFormPage(
                        shopId: shopId,
                        shop: shop,
                        serviceId: serviceId,
                        service: service,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// Swipeable photos with dots. Tap a photo to see it in full screen.
class ServiceGallery extends StatefulWidget {
  final List<String> photos;

  const ServiceGallery({super.key, required this.photos});

  @override
  State<ServiceGallery> createState() => _ServiceGalleryState();
}

class _ServiceGalleryState extends State<ServiceGallery> {
  int current = 0;

  @override
  Widget build(BuildContext context) {
    if (widget.photos.isEmpty) {
      return const ShopImage(url: null, width: double.infinity, height: 200);
    }

    return Column(
      children: [
        SizedBox(
          height: 240,
          child: PageView.builder(
            itemCount: widget.photos.length,
            onPageChanged: (i) => setState(() => current = i),
            itemBuilder: (context, i) {
              return GestureDetector(
                onTap: () =>
                    openImageViewer(context, widget.photos, initialIndex: i),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: ShopImage(
                    url: widget.photos[i],
                    width: double.infinity,
                    height: 240,
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        if (widget.photos.length > 1)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(widget.photos.length, (i) {
              return AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: current == i ? 20 : 8,
                height: 8,
                margin: const EdgeInsets.symmetric(horizontal: 3),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  color: current == i
                      ? Colors.purple.shade600
                      : Colors.grey.shade300,
                ),
              );
            }),
          ),
        const SizedBox(height: 4),
        Text(
          "Tap a photo to view it full screen",
          style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
        ),
        const SizedBox(height: 4),
      ],
    );
  }
}