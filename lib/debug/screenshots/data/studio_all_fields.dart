/// A copy of `docs/form-samples/all_field_types.json` for the studio (a test
/// keeps the two the same).
const studioAllFieldsReply = r'''
{
  "type": "sd",
  "action": "tstruct.get",
  "reqId": "m-1",
  "ok": true,
  "data": {
    "tstruct": {
      "name": "all_field_types",
      "caption": "All field types",
      "description": "A made-up form with every field type and variant.",
      "owner": "sample.owner",
      "allowForward": true,
      "saveToDb": true,
      "keyField": "title",
      "sections": [
        {
          "name": "main",
          "caption": "Request",
          "condition": null
        },
        {
          "name": "people",
          "caption": "People and lists",
          "condition": null
        },
        {
          "name": "lookups",
          "caption": "Lookups",
          "condition": null
        },
        {
          "name": "conditions",
          "caption": "Shown when needed",
          "condition": null
        },
        {
          "name": "capture",
          "caption": "Capture",
          "condition": null
        },
        {
          "name": "travel",
          "caption": "Travel",
          "condition": {
            "field": "urgent",
            "op": "eq",
            "value": "Yes"
          }
        },
        {
          "name": "items",
          "caption": "Items",
          "condition": null,
          "grid": true
        }
      ],
      "fields": [
        {
          "name": "docId",
          "type": "autogenerate",
          "caption": "Doc ID",
          "required": false,
          "section": "main",
          "condition": null,
          "prefix": "REQ-",
          "suffix": "/26",
          "digits": 4,
          "start": 1,
          "resetEvery": "year"
        },
        {
          "name": "title",
          "type": "text",
          "caption": "Title",
          "required": true,
          "section": "main",
          "condition": null,
          "length": 100,
          "unique": true,
          "uniqueMessage": "This title is already used.",
          "multiline": false,
          "rich": false
        },
        {
          "name": "details",
          "type": "text",
          "caption": "Details",
          "required": false,
          "section": "main",
          "condition": null,
          "multiline": true,
          "rich": false,
          "length": 500,
          "requiredWhen": {
            "field": "priority",
            "op": "eq",
            "value": "High"
          }
        },
        {
          "name": "channel",
          "type": "text",
          "caption": "Channel",
          "required": false,
          "section": "main",
          "condition": null,
          "hidden": true,
          "default": "mobile"
        },
        {
          "name": "quantity",
          "type": "wholenumber",
          "caption": "Quantity",
          "required": true,
          "section": "main",
          "condition": null,
          "min": 1,
          "max": 999,
          "length": 3,
          "default": "1"
        },
        {
          "name": "rate",
          "type": "number",
          "caption": "Rate",
          "required": true,
          "section": "main",
          "condition": null,
          "min": 0,
          "max": 100000,
          "length": 8,
          "decimals": 2
        },
        {
          "name": "total",
          "type": "number",
          "caption": "Total",
          "required": false,
          "section": "main",
          "condition": null,
          "calc": {
            "expr": "quantity*rate"
          }
        },
        {
          "name": "advance",
          "type": "number",
          "caption": "Advance amount",
          "required": false,
          "section": "main",
          "condition": null,
          "calc": {
            "expr": "total*0.1",
            "editable": true
          },
          "decimals": 2
        },
        {
          "name": "totalKey",
          "type": "number",
          "caption": "Total key",
          "required": false,
          "section": "main",
          "condition": null,
          "hidden": true,
          "calc": {
            "expr": "total*100"
          }
        },
        {
          "name": "needBy",
          "type": "date",
          "caption": "Need by",
          "required": false,
          "section": "main",
          "condition": null,
          "defaultNow": true,
          "min": "2026-01-01",
          "max": "2030-12-31",
          "rule": {
            "expr": "DaysElapsed(Date(),needBy)>=0",
            "message": "Need by cannot be in the past."
          }
        },
        {
          "name": "needAt",
          "type": "time",
          "caption": "Need at",
          "required": false,
          "section": "main",
          "condition": null,
          "defaultNow": false,
          "min": "09:00",
          "max": "18:00"
        },
        {
          "name": "loggedOn",
          "type": "date",
          "caption": "Logged on",
          "required": false,
          "section": "main",
          "condition": null,
          "readOnly": true,
          "defaultNow": true
        },
        {
          "name": "urgent",
          "type": "toggle",
          "caption": "Urgent",
          "required": false,
          "section": "main",
          "condition": null,
          "default": "No"
        },
        {
          "name": "contact",
          "type": "email",
          "caption": "Contact email",
          "required": false,
          "section": "main",
          "condition": null
        },
        {
          "name": "website",
          "type": "url",
          "caption": "Website",
          "required": false,
          "section": "main",
          "condition": null
        },
        {
          "name": "phone",
          "type": "mobile",
          "caption": "Mobile number",
          "required": false,
          "section": "main",
          "condition": null,
          "withCountryCode": true,
          "countryPicker": true,
          "defaultCountry": "IN"
        },
        {
          "name": "priority",
          "type": "list",
          "caption": "Priority",
          "required": false,
          "section": "main",
          "condition": null,
          "options": [
            "Low",
            "Medium",
            "High",
            "Urgent"
          ],
          "multi": false,
          "default": "Medium"
        },
        {
          "name": "tags",
          "type": "list",
          "caption": "Tags",
          "required": false,
          "section": "main",
          "condition": null,
          "options": [
            "Hardware",
            "Software",
            "Travel",
            "Training"
          ],
          "multi": true
        },
        {
          "name": "branch",
          "type": "list",
          "caption": "Branch",
          "required": false,
          "section": "people",
          "condition": null,
          "source": "branches",
          "multi": false,
          "myBranch": true,
          "options": [
            "Head Office",
            "Plant One"
          ],
          "prefill": "branch"
        },
        {
          "name": "department",
          "type": "list",
          "caption": "Department",
          "required": false,
          "section": "people",
          "condition": null,
          "source": "departments",
          "multi": false,
          "options": [
            "Operations",
            "Sales"
          ]
        },
        {
          "name": "designations",
          "type": "list",
          "caption": "Designations",
          "required": false,
          "section": "people",
          "condition": null,
          "source": "designations",
          "multi": true,
          "allowAll": true,
          "options": [
            "Analyst",
            "Manager"
          ]
        },
        {
          "name": "ticketCategory",
          "type": "list",
          "caption": "Ticket Category",
          "required": false,
          "section": "people",
          "condition": null,
          "source": "categories",
          "multi": false,
          "options": [
            "Employee",
            "Vendor"
          ]
        },
        {
          "name": "affiliate",
          "type": "list",
          "caption": "Affiliate",
          "required": false,
          "section": "people",
          "condition": null,
          "source": "affiliates",
          "multi": false,
          "options": [
            "Sample Supplies"
          ]
        },
        {
          "name": "roles",
          "type": "list",
          "caption": "Roles",
          "required": false,
          "section": "people",
          "condition": null,
          "source": "roles",
          "multi": false,
          "options": [
            "Reviewer",
            "Approver"
          ]
        },
        {
          "name": "assignedTo",
          "type": "list",
          "caption": "Assigned To",
          "required": true,
          "section": "people",
          "condition": null,
          "source": "users",
          "multi": false,
          "labelProp": "name",
          "saveProp": "username",
          "subject": true,
          "involve": true,
          "options": [
            "sample.asha",
            "sample.bala"
          ],
          "optionLabels": {
            "sample.asha": "Asha Sample",
            "sample.bala": "Bala Sample"
          },
          "optionData": {
            "sample.asha": {
              "city": "Pune"
            },
            "sample.bala": {
              "city": "Chennai"
            }
          }
        },
        {
          "name": "helper",
          "type": "list",
          "caption": "Helper",
          "required": false,
          "section": "people",
          "condition": null,
          "source": "users",
          "multi": false,
          "dependsOn": {
            "field": "department",
            "prop": "department"
          },
          "options": [
            "sample.asha",
            "sample.bala"
          ],
          "optionLabels": {
            "sample.asha": "Asha Sample",
            "sample.bala": "Bala Sample"
          },
          "optionProps": {
            "sample.asha": "Operations",
            "sample.bala": [
              "Operations",
              "Sales"
            ]
          }
        },
        {
          "name": "reviewer",
          "type": "list",
          "caption": "Reviewer",
          "required": false,
          "section": "people",
          "condition": null,
          "source": "people",
          "multi": false,
          "labelProp": "name",
          "saveProp": "username",
          "where": {
            "designation": "Manager"
          },
          "peopleQuery": {
            "params": {
              "department": {
                "field": "department"
              }
            },
            "where": {
              "all": [
                {
                  "field": "department",
                  "op": "eq",
                  "param": "department"
                }
              ]
            },
            "columns": [
              "city"
            ]
          }
        },
        {
          "name": "asset",
          "type": "list",
          "caption": "Asset",
          "required": false,
          "section": "people",
          "condition": null,
          "source": "isource:assets",
          "multi": false,
          "options": [
            "A-100",
            "A-200"
          ],
          "optionLabels": {
            "A-100": "Laptop",
            "A-200": "Projector"
          },
          "optionData": {
            "A-100": {
              "serial": "SN-100"
            },
            "A-200": {
              "serial": "SN-200"
            }
          }
        },
        {
          "name": "state",
          "type": "list",
          "caption": "Status",
          "required": false,
          "section": "people",
          "condition": null,
          "options": [
            "Open",
            "In progress",
            "Closed"
          ],
          "multi": false,
          "status": true,
          "statusLocked": true,
          "finalOptions": [
            "Closed"
          ],
          "statusWho": {
            "Closed": {
              "designations": [
                "Manager"
              ]
            }
          }
        },
        {
          "name": "customer",
          "type": "selection",
          "caption": "Customer",
          "required": true,
          "section": "lookups",
          "condition": null,
          "allowTyping": false,
          "api": null,
          "source": {
            "type": "query",
            "form": "sample_customer",
            "valueField": "name",
            "labelField": "name",
            "columns": [
              "code",
              "city"
            ],
            "where": {
              "all": [
                {
                  "field": "active",
                  "op": "eq",
                  "value": "Yes"
                }
              ]
            },
            "sort": {
              "field": "name",
              "dir": "asc"
            },
            "limit": 500
          }
        },
        {
          "name": "contactPerson",
          "type": "selection",
          "caption": "Contact person",
          "required": false,
          "section": "lookups",
          "condition": null,
          "api": null,
          "allowTyping": false,
          "source": {
            "type": "query",
            "form": "sample_contact",
            "valueField": "name",
            "labelField": "name",
            "params": {
              "customer": {
                "field": "customer"
              }
            },
            "where": {
              "all": [
                {
                  "field": "customer",
                  "op": "eq",
                  "param": "customer"
                }
              ]
            }
          }
        },
        {
          "name": "product",
          "type": "selection",
          "caption": "Product",
          "required": false,
          "section": "lookups",
          "condition": null,
          "api": null,
          "allowTyping": false,
          "source": {
            "type": "datasource",
            "name": "sample_products",
            "params": {
              "region": {
                "value": "south"
              }
            },
            "valueColumn": "sku",
            "labelColumn": "title"
          }
        },
        {
          "name": "postalArea",
          "type": "selection",
          "caption": "Postal area",
          "required": false,
          "section": "lookups",
          "condition": null,
          "api": null,
          "allowTyping": true,
          "source": {
            "type": "api",
            "name": "sample_areas",
            "params": {
              "city": {
                "field": "customerCity"
              }
            },
            "valueColumn": "code",
            "labelColumn": "area"
          }
        },
        {
          "name": "colours",
          "type": "selection",
          "caption": "Colours",
          "required": false,
          "section": "lookups",
          "condition": null,
          "api": null,
          "multi": true,
          "allowTyping": false,
          "source": {
            "type": "query",
            "form": "sample_colour",
            "valueField": "colour",
            "labelField": "colour"
          }
        },
        {
          "name": "customerCode",
          "type": "text",
          "caption": "Customer code",
          "required": false,
          "section": "lookups",
          "condition": null,
          "autoFill": true,
          "fillFrom": "customer",
          "sourceProp": "code",
          "multiline": false,
          "rich": false
        },
        {
          "name": "customerCity",
          "type": "fill",
          "caption": "Customer city",
          "required": false,
          "section": "lookups",
          "condition": null,
          "fillFrom": "customer",
          "sourceProp": "city"
        },
        {
          "name": "lastNote",
          "type": "text",
          "caption": "Last note",
          "required": false,
          "section": "lookups",
          "condition": null,
          "multiline": false,
          "rich": false,
          "fetch": {
            "type": "query",
            "form": "sample_visit",
            "valueField": "note",
            "labelField": "note",
            "params": {
              "customer": {
                "field": "customer"
              }
            },
            "where": {
              "all": [
                {
                  "field": "customer",
                  "op": "eq",
                  "param": "customer"
                }
              ]
            },
            "sort": {
              "field": "when",
              "dir": "desc"
            },
            "limit": 1
          }
        },
        {
          "name": "lockRegion",
          "type": "toggle",
          "caption": "Change the region",
          "required": false,
          "section": "lookups",
          "condition": null,
          "default": "No"
        },
        {
          "name": "region",
          "type": "text",
          "caption": "Region",
          "required": false,
          "section": "lookups",
          "condition": null,
          "multiline": false,
          "rich": false,
          "inherit": {
            "from": "customer",
            "field": "region",
            "lock": "lockRegion"
          }
        },
        {
          "name": "reason",
          "type": "text",
          "caption": "Reason for urgency",
          "required": true,
          "section": "conditions",
          "condition": {
            "field": "urgent",
            "op": "eq",
            "value": "Yes"
          },
          "multiline": false,
          "rich": false
        },
        {
          "name": "escalation",
          "type": "text",
          "caption": "Escalate to",
          "required": false,
          "section": "conditions",
          "condition": {
            "all": [
              {
                "field": "urgent",
                "op": "eq",
                "value": "Yes"
              },
              {
                "field": "priority",
                "op": "in",
                "value": [
                  "High",
                  "Urgent"
                ]
              }
            ]
          },
          "multiline": false,
          "rich": false
        },
        {
          "name": "followUp",
          "type": "date",
          "caption": "Follow up on",
          "required": false,
          "section": "conditions",
          "condition": {
            "any": [
              {
                "field": "priority",
                "op": "eq",
                "value": "High"
              },
              {
                "field": "quantity",
                "op": "gt",
                "value": 10
              }
            ]
          },
          "defaultNow": false
        },
        {
          "name": "limitNote",
          "type": "text",
          "caption": "Limit note",
          "required": false,
          "section": "conditions",
          "condition": {
            "field": "total",
            "op": "gte",
            "value": 1000,
            "match": "any",
            "also": [
              {
                "field": "advance",
                "op": "gt",
                "valueField": "rate"
              }
            ]
          },
          "multiline": false,
          "rich": false
        },
        {
          "name": "serial",
          "type": "barcode",
          "caption": "Serial barcode",
          "required": false,
          "section": "capture",
          "condition": null
        },
        {
          "name": "photo",
          "type": "file",
          "caption": "Photo",
          "required": false,
          "section": "capture",
          "condition": null,
          "multi": false
        },
        {
          "name": "attachments",
          "type": "file",
          "caption": "Attachments",
          "required": false,
          "section": "capture",
          "condition": null,
          "multi": true
        },
        {
          "name": "fee",
          "type": "payment",
          "caption": "Fee",
          "required": false,
          "section": "capture",
          "condition": null,
          "amount": 250,
          "currency": "INR",
          "methods": [
            "Cash",
            "Card",
            "UPI"
          ]
        },
        {
          "name": "appointment",
          "type": "slot",
          "caption": "Appointment",
          "required": false,
          "section": "capture",
          "condition": null,
          "of": "assignedTo"
        },
        {
          "name": "site",
          "type": "location",
          "caption": "Site location",
          "required": true,
          "section": "capture",
          "condition": null,
          "defaultNow": false
        },
        {
          "name": "openedAt",
          "type": "location",
          "caption": "Opened at",
          "required": false,
          "section": "capture",
          "condition": null,
          "readOnly": true,
          "defaultNow": true
        },
        {
          "name": "meetAt",
          "type": "location",
          "caption": "Meeting place",
          "required": false,
          "section": "capture",
          "condition": null
        },
        {
          "name": "mode",
          "type": "list",
          "caption": "Mode of travel",
          "required": false,
          "section": "travel",
          "condition": null,
          "options": [
            "Road",
            "Rail",
            "Air"
          ],
          "multi": false
        },
        {
          "name": "travelDate",
          "type": "date",
          "caption": "Travel date",
          "required": false,
          "section": "travel",
          "condition": null,
          "defaultNow": false
        },
        {
          "name": "itemType",
          "type": "list",
          "caption": "Item type",
          "required": true,
          "section": "items",
          "condition": null,
          "options": [
            "Part",
            "Service"
          ],
          "multi": false
        },
        {
          "name": "description",
          "type": "text",
          "caption": "Description",
          "required": false,
          "section": "items",
          "condition": null,
          "multiline": false,
          "rich": false
        },
        {
          "name": "qty",
          "type": "wholenumber",
          "caption": "Qty",
          "required": true,
          "section": "items",
          "condition": null,
          "min": 1
        },
        {
          "name": "price",
          "type": "number",
          "caption": "Unit price",
          "required": false,
          "section": "items",
          "condition": null,
          "decimals": 2
        },
        {
          "name": "amount",
          "type": "number",
          "caption": "Line amount",
          "required": false,
          "section": "items",
          "condition": null,
          "calc": {
            "expr": "qty*price"
          }
        }
      ]
    },
    "rev": "0123456789abcdef"
  }
}
''';
